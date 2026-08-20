import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import bcrypt from "npm:bcryptjs@2.4.3";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const MIN_VAULT_PIN_LENGTH = 6;
const MAX_VAULT_PIN_LENGTH = 12;
const MAX_VERIFY_ATTEMPTS = 8;
const VERIFY_WINDOW_MS = 15 * 60 * 1000;
const BCRYPT_ROUNDS = 10;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

type Action = "status" | "vault_setup" | "vault_verify" | "vault_change";

interface RequestBody {
  action?: Action;
  vault_pin?: string;
  new_vault_pin?: string;
  vault_salt?: string;
  vault_wrapped_dek?: string;
}

type LockRow = {
  user_id: string;
  vault_pin_hash: string | null;
  vault_salt: string | null;
  vault_wrapped_dek: string | null;
  vault_failed_verify_count: number;
  vault_failed_verify_window_start: string | null;
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return json({ ok: true }, 200);
  }

  if (req.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return json({ error: "Missing authorization" }, 401);
    }

    const userClient = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
      global: { headers: { Authorization: authHeader } },
    });
    const adminClient = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY);

    const {
      data: { user },
      error: userError,
    } = await userClient.auth.getUser();
    if (userError || !user) {
      return json({ error: "Unauthorized" }, 401);
    }

    const body = (await req.json()) as RequestBody;
    const action = body.action;
    if (!action) {
      return json({ error: "action is required" }, 400);
    }

    switch (action) {
      case "status":
        return await handleStatus(adminClient, user.id);
      case "vault_setup":
        return await handleVaultSetup(adminClient, user.id, body);
      case "vault_verify":
        return await handleVaultVerify(adminClient, user.id, body);
      case "vault_change":
        return await handleVaultChange(adminClient, user.id, body);
      default:
        return json({ error: "Unknown action" }, 400);
    }
  } catch (error) {
    console.error("taskflow-vault-lock error", error);
    return json({ error: "Internal server error" }, 500);
  }
});

async function handleStatus(
  admin: ReturnType<typeof createClient>,
  userId: string,
) {
  const { data, error } = await admin
    .from("taskflow_vault_locks")
    .select("vault_pin_hash, vault_salt, vault_wrapped_dek")
    .eq("user_id", userId)
    .maybeSingle();

  if (error) throw error;

  return json({
    vault_configured: isVaultConfigured(data),
  });
}

async function handleVaultSetup(
  admin: ReturnType<typeof createClient>,
  userId: string,
  body: RequestBody,
) {
  const pin = (body.vault_pin ?? "").trim();
  const salt = (body.vault_salt ?? "").trim();
  const wrappedDek = (body.vault_wrapped_dek ?? "").trim();
  const pinError = validateVaultPin(pin);
  if (pinError || !salt || !wrappedDek || salt.length > 128 ||
    wrappedDek.length > 512) {
    return json({ ok: false, vault_configured: false }, 200);
  }

  const lock = await loadLock(admin, userId);
  if (lock && isVaultConfigured(lock)) {
    return json({ ok: false, vault_configured: true }, 200);
  }

  const vaultHash = bcrypt.hashSync(pin, BCRYPT_ROUNDS);
  const { error } = await admin.from("taskflow_vault_locks").upsert({
    user_id: userId,
    vault_pin_hash: vaultHash,
    vault_salt: salt,
    vault_wrapped_dek: wrappedDek,
    vault_failed_verify_count: 0,
    vault_failed_verify_window_start: null,
    updated_at: new Date().toISOString(),
  });
  if (error) throw error;

  return json({
    ok: true,
    vault_configured: true,
    vault_salt: salt,
    vault_wrapped_dek: wrappedDek,
  });
}

async function handleVaultVerify(
  admin: ReturnType<typeof createClient>,
  userId: string,
  body: RequestBody,
) {
  const pin = (body.vault_pin ?? "").trim();
  const lock = await loadLock(admin, userId);
  if (!lock || !isVaultConfigured(lock)) {
    return json({ ok: false, vault_configured: false }, 200);
  }

  if (await isVaultRateLimited(admin, lock)) {
    return json({ ok: false, vault_configured: true }, 200);
  }

  const pinError = validateVaultPin(pin);
  if (pinError) {
    await recordVaultFailedVerify(admin, lock);
    return json({ ok: false, vault_configured: true }, 200);
  }

  const matches = bcrypt.compareSync(pin, lock.vault_pin_hash!);
  if (!matches) {
    await recordVaultFailedVerify(admin, lock);
    return json({ ok: false, vault_configured: true }, 200);
  }

  await clearVaultFailedVerify(admin, userId);
  return json({
    ok: true,
    vault_configured: true,
    vault_salt: lock.vault_salt,
    vault_wrapped_dek: lock.vault_wrapped_dek,
  });
}

async function handleVaultChange(
  admin: ReturnType<typeof createClient>,
  userId: string,
  body: RequestBody,
) {
  const currentPin = (body.vault_pin ?? "").trim();
  const newPin = (body.new_vault_pin ?? "").trim();
  const salt = (body.vault_salt ?? "").trim();
  const wrappedDek = (body.vault_wrapped_dek ?? "").trim();
  const lock = await loadLock(admin, userId);
  if (!lock || !lock.vault_pin_hash) {
    return json({ ok: false, vault_configured: false }, 200);
  }

  if (await isVaultRateLimited(admin, lock)) {
    return json({ ok: false, vault_configured: true }, 200);
  }

  if (
    validateVaultPin(currentPin) ||
    validateVaultPin(newPin) ||
    !salt ||
    !wrappedDek ||
    salt.length > 128 ||
    wrappedDek.length > 512
  ) {
    await recordVaultFailedVerify(admin, lock);
    return json({ ok: false, vault_configured: true }, 200);
  }

  const matches = bcrypt.compareSync(currentPin, lock.vault_pin_hash);
  if (!matches) {
    await recordVaultFailedVerify(admin, lock);
    return json({ ok: false, vault_configured: true }, 200);
  }

  const vaultHash = bcrypt.hashSync(newPin, BCRYPT_ROUNDS);
  const { error } = await admin
    .from("taskflow_vault_locks")
    .update({
      vault_pin_hash: vaultHash,
      vault_salt: salt,
      vault_wrapped_dek: wrappedDek,
      vault_failed_verify_count: 0,
      vault_failed_verify_window_start: null,
      updated_at: new Date().toISOString(),
    })
    .eq("user_id", userId);
  if (error) throw error;

  return json({
    ok: true,
    vault_configured: true,
    vault_salt: salt,
    vault_wrapped_dek: wrappedDek,
  });
}

async function loadLock(
  admin: ReturnType<typeof createClient>,
  userId: string,
): Promise<LockRow | null> {
  const { data, error } = await admin
    .from("taskflow_vault_locks")
    .select(
      "user_id, vault_pin_hash, vault_salt, vault_wrapped_dek, vault_failed_verify_count, vault_failed_verify_window_start",
    )
    .eq("user_id", userId)
    .maybeSingle();
  if (error) throw error;
  return data as LockRow | null;
}

async function isVaultRateLimited(
  admin: ReturnType<typeof createClient>,
  lock: LockRow,
): Promise<boolean> {
  if (!lock.vault_failed_verify_window_start) return false;
  const windowStart = new Date(lock.vault_failed_verify_window_start).getTime();
  const elapsed = Date.now() - windowStart;
  if (elapsed > VERIFY_WINDOW_MS) {
    await clearVaultFailedVerify(admin, lock.user_id);
    return false;
  }
  return lock.vault_failed_verify_count >= MAX_VERIFY_ATTEMPTS;
}

async function recordVaultFailedVerify(
  admin: ReturnType<typeof createClient>,
  lock: LockRow,
) {
  const now = new Date();
  const windowStart = lock.vault_failed_verify_window_start
    ? new Date(lock.vault_failed_verify_window_start)
    : null;
  const inWindow = windowStart &&
    now.getTime() - windowStart.getTime() <= VERIFY_WINDOW_MS;

  const { error } = await admin
    .from("taskflow_vault_locks")
    .update({
      vault_failed_verify_count: inWindow
        ? lock.vault_failed_verify_count + 1
        : 1,
      vault_failed_verify_window_start: inWindow
        ? lock.vault_failed_verify_window_start
        : now.toISOString(),
      updated_at: now.toISOString(),
    })
    .eq("user_id", lock.user_id);
  if (error) throw error;
}

async function clearVaultFailedVerify(
  admin: ReturnType<typeof createClient>,
  userId: string,
) {
  const { error } = await admin
    .from("taskflow_vault_locks")
    .update({
      vault_failed_verify_count: 0,
      vault_failed_verify_window_start: null,
      updated_at: new Date().toISOString(),
    })
    .eq("user_id", userId);
  if (error) throw error;
}

function validateVaultPin(pin: string): string | null {
  if (!/^\d+$/.test(pin)) return "PIN must be digits only";
  if (pin.length < MIN_VAULT_PIN_LENGTH) {
    return `PIN must be at least ${MIN_VAULT_PIN_LENGTH} digits`;
  }
  if (pin.length > MAX_VAULT_PIN_LENGTH) {
    return `PIN must be at most ${MAX_VAULT_PIN_LENGTH} digits`;
  }
  const weak = new Set([
    "000000",
    "111111",
    "222222",
    "333333",
    "444444",
    "555555",
    "666666",
    "777777",
    "888888",
    "999999",
    "123456",
    "654321",
    "123123",
    "121212",
    "112233",
  ]);
  if (weak.has(pin)) return "PIN is too weak";
  return null;
}

function isVaultConfigured(lock: {
  vault_pin_hash: string | null;
  vault_salt?: string | null;
  vault_wrapped_dek?: string | null;
} | null): boolean {
  if (!lock) return false;
  return lock.vault_pin_hash != null &&
    lock.vault_salt != null &&
    lock.vault_wrapped_dek != null;
}

function json(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
