import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const refineSchema = {
  type: "object",
  properties: {
    deleteTaskIds: {
      type: "array",
      items: { type: "string" },
      description:
        "IDs of NEW Magic candidate tasks that are unnecessary or duplicate. Only use candidateIds.",
    },
    edges: {
      type: "array",
      items: {
        type: "object",
        properties: {
          fromTaskId: { type: "string" },
          toTaskId: { type: "string" },
        },
        required: ["fromTaskId", "toTaskId"],
        additionalProperties: false,
      },
      description:
        "Desired prerequisite→dependent edges among kept tasks and the goal. Prefer a linear chain when order matters. Use parallel fan-in (multiple from→goal or from→merge) only when independent workstreams are valuable. Every kept candidate should reach the goal.",
    },
    reverseEdges: {
      type: "array",
      items: {
        type: "object",
        properties: {
          fromTaskId: { type: "string" },
          toTaskId: { type: "string" },
        },
        required: ["fromTaskId", "toTaskId"],
        additionalProperties: false,
      },
      description:
        "Existing edges outside the Magic rewrite where parent/child roles are backwards and should be reversed (from→to becomes to→from).",
    },
    summary: {
      type: "string",
      description: "One short sentence describing what was cleaned up.",
    },
  },
  required: ["deleteTaskIds", "edges", "reverseEdges", "summary"],
  additionalProperties: false,
} as const;

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader?.startsWith("Bearer ")) {
      return jsonResponse({ error: "Missing authorization" }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const token = authHeader.replace("Bearer ", "");
    const {
      data: { user },
      error: userError,
    } = await supabase.auth.getUser(token);
    if (userError || !user) {
      return jsonResponse({ error: "Unauthorized" }, 401);
    }

    const openaiKey = Deno.env.get("OPENAI_API_KEY");
    if (!openaiKey) {
      return jsonResponse({ error: "OPENAI_API_KEY is not configured" }, 500);
    }

    const payload = await req.json() as {
      goalId?: unknown;
      candidateIds?: unknown;
      tasks?: unknown;
      dependencies?: unknown;
    };

    const goalId = typeof payload.goalId === "string" ? payload.goalId : "";
    const candidateIds = Array.isArray(payload.candidateIds)
      ? payload.candidateIds.filter((id): id is string => typeof id === "string")
      : [];
    const tasks = Array.isArray(payload.tasks) ? payload.tasks : [];
    const dependencies = Array.isArray(payload.dependencies)
      ? payload.dependencies
      : [];

    if (!goalId || candidateIds.length === 0) {
      return jsonResponse(
        { error: "goalId and candidateIds are required" },
        400,
      );
    }

    const system = [
      "You clean up a task dependency graph after Magic ToDo generation.",
      "Edges mean prerequisite → dependent (from must finish before to).",
      "Goals:",
      "1) Remove unnecessary or repeated NEW Magic tasks (deleteTaskIds). Only delete IDs from candidateIds — never delete older project tasks.",
      "2) If a new Magic task duplicates an existing task, delete the NEW candidate and reuse the existing task ID inside edges.",
      "3) Produce edges for the desired subgraph among kept tasks and goalId. Prefer a linear chain when sequence matters. Use parallel lineages only when valuable: independent workstreams that both matter for the goal should fan into a merge step or directly into the goal. Do not force parallelism.",
      "4) Every kept candidate should be able to reach the goal through edges.",
      "5) If an existing edge outside that rewrite has parent/child backwards, list it in reverseEdges as the CURRENT from→to edge to flip.",
      "6) Prefer minimal changes. If the generated graph is already good, keep its shape in edges (including any intentional parallel fan-in).",
      "Respond only with the JSON schema.",
    ].join(" ");

    const userContent = JSON.stringify({
      goalId,
      candidateIds,
      tasks,
      dependencies,
      note:
        "Analyze duplicates/redundancy, parent/child direction, and whether parallel vs linear structure best serves the goal.",
    });

    const openaiRes = await fetch("https://api.openai.com/v1/chat/completions", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${openaiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: "gpt-4o-mini",
        temperature: 0.2,
        messages: [
          { role: "system", content: system },
          { role: "user", content: userContent },
        ],
        response_format: {
          type: "json_schema",
          json_schema: {
            name: "magic_todo_refine",
            strict: true,
            schema: refineSchema,
          },
        },
      }),
    });

    if (!openaiRes.ok) {
      const detail = await openaiRes.text();
      console.error("OpenAI error", openaiRes.status, detail);
      return jsonResponse(
        { error: "OpenAI request failed", detail: detail.slice(0, 500) },
        502,
      );
    }

    const completion = await openaiRes.json() as {
      choices?: Array<{ message?: { content?: string } }>;
    };
    const content = completion.choices?.[0]?.message?.content;
    if (!content) {
      return jsonResponse({ error: "Empty model response" }, 502);
    }

    const parsed = JSON.parse(content) as {
      deleteTaskIds?: unknown;
      edges?: unknown;
      reverseEdges?: unknown;
      summary?: unknown;
    };

    const candidateSet = new Set(candidateIds);
    const deleteTaskIds = Array.isArray(parsed.deleteTaskIds)
      ? parsed.deleteTaskIds
        .filter((id): id is string => typeof id === "string")
        .filter((id) => candidateSet.has(id) && id !== goalId)
      : [];

    const deleteSet = new Set(deleteTaskIds);

    function parseEdges(raw: unknown): Array<{ fromTaskId: string; toTaskId: string }> {
      const out: Array<{ fromTaskId: string; toTaskId: string }> = [];
      if (!Array.isArray(raw)) return out;
      const seen = new Set<string>();
      for (const edge of raw) {
        if (!edge || typeof edge !== "object") continue;
        const row = edge as { fromTaskId?: unknown; toTaskId?: unknown };
        const fromTaskId = typeof row.fromTaskId === "string"
          ? row.fromTaskId
          : "";
        const toTaskId = typeof row.toTaskId === "string" ? row.toTaskId : "";
        if (!fromTaskId || !toTaskId || fromTaskId === toTaskId) continue;
        if (deleteSet.has(fromTaskId) || deleteSet.has(toTaskId)) continue;
        const key = `${fromTaskId}->${toTaskId}`;
        if (seen.has(key)) continue;
        seen.add(key);
        out.push({ fromTaskId, toTaskId });
      }
      return out;
    }

    const edges = parseEdges(parsed.edges);
    const reverseEdges = parseEdges(parsed.reverseEdges);

    const summary = typeof parsed.summary === "string" && parsed.summary.trim()
      ? parsed.summary.trim()
      : "Refined Magic ToDo lineage";

    return jsonResponse({
      deleteTaskIds,
      edges,
      reverseEdges,
      summary,
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    console.error("magic-todo-refine failed", message);
    return jsonResponse({ error: message }, 500);
  }
});
