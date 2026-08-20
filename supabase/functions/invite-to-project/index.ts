import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const DEFAULT_APP_URL = "https://tasksflow-web.web.app";
const DEFAULT_FROM_EMAIL = "TaskFlow <noreply@it-pros.us>";

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function normalizeEmail(email: string): string {
  return email.trim().toLowerCase();
}

function escapeHtml(value: string): string {
  return value
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

async function sendInviteEmail(args: {
  resendKey: string;
  fromEmail: string;
  toEmail: string;
  projectName: string;
  inviterLabel: string;
  signInUrl: string;
}): Promise<{ ok: true; id?: string } | { ok: false; error: string }> {
  const projectName = escapeHtml(args.projectName);
  const inviterLabel = escapeHtml(args.inviterLabel);
  const toEmail = escapeHtml(args.toEmail);
  const signInUrl = escapeHtml(args.signInUrl);

  const html = `
    <div style="font-family: -apple-system, BlinkMacSystemFont, Segoe UI, Roboto, sans-serif; line-height: 1.5; color: #111;">
      <p><strong>${inviterLabel}</strong> invited you to collaborate on
        <strong>${projectName}</strong> in TaskFlow.</p>
      <p>Sign in with <strong>${toEmail}</strong> to accept the invite and open the project.</p>
      <p style="margin: 24px 0;">
        <a href="${signInUrl}"
           style="background:#2563eb;color:#fff;padding:12px 18px;border-radius:8px;text-decoration:none;display:inline-block;">
          Open TaskFlow
        </a>
      </p>
      <p style="color:#666;font-size:13px;">If the button does not work, open:<br>${signInUrl}</p>
    </div>
  `;

  const text =
    `${args.inviterLabel} invited you to collaborate on "${args.projectName}" in TaskFlow.\n\n` +
    `Sign in with ${args.toEmail} to accept:\n${args.signInUrl}\n`;

  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${args.resendKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      from: args.fromEmail,
      to: [args.toEmail],
      subject: `You're invited to ${args.projectName} on TaskFlow`,
      html,
      text,
    }),
  });

  const bodyText = await res.text();
  if (!res.ok) {
    console.error("Resend failed:", res.status, bodyText);
    let detail = bodyText;
    try {
      const parsed = JSON.parse(bodyText) as { message?: string; error?: string };
      detail = parsed.message ?? parsed.error ?? bodyText;
    } catch {
      // keep raw body
    }
    return { ok: false, error: detail || `Resend HTTP ${res.status}` };
  }

  let id: string | undefined;
  try {
    const parsed = JSON.parse(bodyText) as { id?: string };
    id = parsed.id;
  } catch {
    // ignore
  }
  return { ok: true, id };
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
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const resendKey = Deno.env.get("RESEND_API_KEY")?.trim() ?? "";
    const fromEmail =
      Deno.env.get("INVITE_FROM_EMAIL")?.trim() || DEFAULT_FROM_EMAIL;

    if (!resendKey) {
      return jsonResponse(
        {
          error:
            "RESEND_API_KEY is not configured for Edge Functions. Set it with: supabase secrets set RESEND_API_KEY=re_...",
        },
        500,
      );
    }

    const userClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const {
      data: { user },
      error: userError,
    } = await userClient.auth.getUser();
    if (userError || !user) {
      return jsonResponse({ error: "Unauthorized" }, 401);
    }

    const body = await req.json() as {
      projectId?: string;
      email?: string;
      appUrl?: string;
    };

    const projectId = body.projectId?.trim();
    const email = body.email ? normalizeEmail(body.email) : "";
    if (!projectId || !email || !email.includes("@")) {
      return jsonResponse({ error: "projectId and a valid email are required" }, 400);
    }

    if (user.email && normalizeEmail(user.email) === email) {
      return jsonResponse({ error: "You cannot invite yourself" }, 400);
    }

    const { data: project, error: projectError } = await userClient
      .from("projects")
      .select("id, name, user_id, is_template, is_hidden")
      .eq("id", projectId)
      .eq("user_id", user.id)
      .maybeSingle();

    if (projectError) {
      return jsonResponse({ error: projectError.message }, 400);
    }
    if (!project) {
      return jsonResponse({ error: "Project not found or you are not the owner" }, 404);
    }
    if (project.is_template) {
      return jsonResponse({ error: "Templates cannot be shared" }, 400);
    }
    if (project.is_hidden) {
      return jsonResponse({ error: "Hidden vault projects cannot be shared" }, 400);
    }

    const admin = createClient(supabaseUrl, serviceRoleKey);

    const { data: existingMember } = await admin
      .from("project_members")
      .select("member_user_id")
      .eq("owner_user_id", user.id)
      .eq("project_id", projectId)
      .limit(100);

    const { data: profile } = await admin
      .from("profiles")
      .select("user_id")
      .eq("email", email)
      .maybeSingle();

    if (profile?.user_id) {
      const already = (existingMember ?? []).some(
        (m: { member_user_id: string }) => m.member_user_id === profile.user_id,
      );
      if (already) {
        return jsonResponse({ error: "User is already a member" }, 409);
      }
    }

    let inviteRow: Record<string, unknown> | null = null;
    const { data: pending } = await admin
      .from("project_invites")
      .select("id, owner_user_id, project_id, email, status, created_at")
      .eq("owner_user_id", user.id)
      .eq("project_id", projectId)
      .eq("email", email)
      .eq("status", "pending")
      .maybeSingle();

    if (pending) {
      inviteRow = pending as Record<string, unknown>;
    } else {
      const { data: inserted, error: insertError } = await admin
        .from("project_invites")
        .insert({
          owner_user_id: user.id,
          project_id: projectId,
          email,
          status: "pending",
          created_by: user.id,
        })
        .select("id, owner_user_id, project_id, email, status, created_at")
        .single();
      if (insertError) {
        return jsonResponse({ error: insertError.message }, 400);
      }
      inviteRow = inserted as Record<string, unknown>;
    }

    inviteRow = {
      ...inviteRow,
      owner_user_id: user.id,
      project_id: projectId,
      email,
      status: (inviteRow["status"] as string | undefined) ?? "pending",
    };

    const appUrl = (body.appUrl ?? Deno.env.get("APP_URL") ?? DEFAULT_APP_URL)
      .replace(/\/$/, "");
    const signInUrl = `${appUrl}/sign-in`;
    const inviterLabel =
      (user.user_metadata?.full_name as string | undefined)?.trim() ||
      (user.user_metadata?.name as string | undefined)?.trim() ||
      user.email ||
      "A TaskFlow user";

    const sent = await sendInviteEmail({
      resendKey,
      fromEmail,
      toEmail: email,
      projectName: project.name as string,
      inviterLabel,
      signInUrl,
    });

    if (!sent.ok) {
      return jsonResponse(
        {
          error: `Invite saved, but email failed to send: ${sent.error}`,
          invite: inviteRow,
          emailSent: false,
        },
        502,
      );
    }

    return jsonResponse({
      invite: inviteRow,
      emailSent: true,
      resendId: sent.id,
      message: `Invitation emailed to ${email}`,
    });
  } catch (e) {
    console.error(e);
    return jsonResponse(
      { error: e instanceof Error ? e.message : "Unexpected error" },
      500,
    );
  }
});
