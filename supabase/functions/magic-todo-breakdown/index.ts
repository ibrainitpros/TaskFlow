import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const subtasksSchema = {
  type: "object",
  properties: {
    subtasks: {
      type: "array",
      items: {
        type: "object",
        properties: {
          title: {
            type: "string",
            description:
              "Short task title — a brief phrase summarizing the step (ideally under 8 words)",
          },
          notes: {
            type: "string",
            description:
              "Detailed description of what to do, criteria, tips, and context",
          },
          after: {
            type: "array",
            items: { type: "integer" },
            description:
              "0-based indices of other steps that must finish before this one. Empty means this step can start immediately (and may run in parallel with other roots).",
          },
        },
        required: ["title", "notes", "after"],
        additionalProperties: false,
      },
      description:
        "Prerequisite steps for the parent task. Prefer a linear chain; use parallel roots only when independent workstreams are clearly valuable.",
    },
  },
  required: ["subtasks"],
  additionalProperties: false,
} as const;

function spicinessGuidance(spiciness: number): string {
  if (spiciness <= 2) {
    return "Return 2–3 high-level summary steps only. Keep each step broad.";
  }
  if (spiciness === 3) {
    return "Return 4–6 standard actionable steps.";
  }
  return "Return 7–12 hyper-granular micro-steps that remove all ambiguity.";
}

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
      taskText?: unknown;
      spiciness?: unknown;
    };
    const taskText = typeof payload.taskText === "string"
      ? payload.taskText.trim()
      : "";
    if (!taskText) {
      return jsonResponse({ error: "taskText is required" }, 400);
    }

    const rawSpiciness = typeof payload.spiciness === "number"
      ? payload.spiciness
      : Number(payload.spiciness);
    const spiciness = Number.isFinite(rawSpiciness)
      ? Math.min(5, Math.max(1, Math.round(rawSpiciness)))
      : 3;

    const system = [
      "You break down a single to-do into prerequisite steps that unlock the parent task.",
      "For each step, provide:",
      "- title: a short phrase that names the idea (ideally under 8 words). Never a long sentence.",
      "- notes: the detailed how-to, acceptance criteria, and helpful context.",
      "- after: 0-based indices of other steps in this array that must finish before this step.",
      "Default to a simple linear chain (step i after [i-1]) when order matters.",
      "Use parallel lineages only when valuable: if two or more workstreams are independent and both truly needed for the goal, give them after: [] (or the same shared prerequisites) so they can proceed in parallel, then converge (later steps list both, or they both feed the parent).",
      "Do not force parallel structure. Prefer linear unless parallelism clearly helps.",
      "Do not put the long description in the title.",
      "Do not repeat the parent task title as a step.",
      "Do not number the titles.",
      "after indices must be valid, must not include the step's own index, and must not create cycles.",
      "Respond only with the JSON schema provided.",
      spicinessGuidance(spiciness),
    ].join(" ");

    const openaiRes = await fetch("https://api.openai.com/v1/chat/completions", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${openaiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: "gpt-4o-mini",
        temperature: 0.4,
        messages: [
          { role: "system", content: system },
          {
            role: "user",
            content:
              `Break down this task (spiciness ${spiciness}/5). Use parallel branches only when valuable:\n${taskText}`,
          },
        ],
        response_format: {
          type: "json_schema",
          json_schema: {
            name: "magic_todo_breakdown",
            strict: true,
            schema: subtasksSchema,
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

    const parsed = JSON.parse(content) as { subtasks?: unknown };
    const subtasks: Array<{ title: string; notes: string; after: number[] }> =
      [];
    if (Array.isArray(parsed.subtasks)) {
      for (const item of parsed.subtasks) {
        if (typeof item === "string") {
          const title = item.trim();
          if (title) {
            subtasks.push({
              title,
              notes: "",
              after: subtasks.length === 0 ? [] : [subtasks.length - 1],
            });
          }
          continue;
        }
        if (item && typeof item === "object") {
          const row = item as {
            title?: unknown;
            notes?: unknown;
            after?: unknown;
          };
          const title = typeof row.title === "string" ? row.title.trim() : "";
          const notes = typeof row.notes === "string" ? row.notes.trim() : "";
          const after = Array.isArray(row.after)
            ? row.after
              .map((v) => typeof v === "number" ? Math.trunc(v) : Number(v))
              .filter((v) => Number.isFinite(v))
            : [];
          if (title) subtasks.push({ title, notes, after });
        }
      }
    }

    if (subtasks.length === 0) {
      return jsonResponse({ error: "No subtasks generated" }, 502);
    }

    // Sanitize after indices (valid, no self-refs, unique).
    for (let i = 0; i < subtasks.length; i++) {
      const seen = new Set<number>();
      const cleaned: number[] = [];
      for (const raw of subtasks[i].after) {
        const j = raw;
        if (!Number.isInteger(j) || j < 0 || j >= subtasks.length || j === i) {
          continue;
        }
        if (seen.has(j)) continue;
        seen.add(j);
        cleaned.push(j);
      }
      subtasks[i].after = cleaned;
    }

    return jsonResponse({ subtasks });
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    console.error("magic-todo-breakdown failed", message);
    return jsonResponse({ error: message }, 500);
  }
});
