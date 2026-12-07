import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

function normalizeHandle(value: string) {
  return value.trim().toLowerCase();
}

function isActiveAdmin(
  row: { active?: unknown; role?: unknown } | null,
) {
  return row?.role === "admin" && row?.active === true;
}

function syntheticEmail(handle: string) {
  const slug = handle
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 32) || "team";
  const suffix = crypto.randomUUID().slice(0, 8);
  return `${slug}-${suffix}@teams.taskops.example`;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: cors });
  }
  if (req.method !== "POST") {
    return json({ error: "method_not_allowed" }, 405);
  }

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anonKey || !serviceKey) {
    return json({ error: "missing_environment" }, 500);
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  const caller = createClient(url, anonKey, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false },
  });

  const { data: { user }, error: userError } = await caller.auth.getUser();
  if (userError || !user) {
    return json({ error: "not_authenticated" }, 401);
  }

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false },
  });

  // app_metadata alone is not enough: a deactivated staff row must lose the
  // console immediately even while its auth token is still valid.
  const { data: adminRow, error: adminError } = await admin
    .from("staff")
    .select("id, role, active")
    .eq("auth_uid", user.id)
    .maybeSingle();

  if (adminError) {
    return json({ error: "staff_lookup_failed" }, 500);
  }
  if (!isActiveAdmin(adminRow)) {
    return json({ error: "not_admin" }, 403);
  }

  const body = await req.json().catch(() => ({}));
  const action = String(body.action ?? "");

  if (action === "create_team") {
    const name = String(body.name ?? "").trim();
    const password = String(body.password ?? "");
    const eventId = String(body.event_id ?? "");
    const color = String(body.color ?? "#3FA9F5");
    const handle = normalizeHandle(name);

    if (!name || !eventId || password.length < 6) {
      return json({ error: "invalid_input" }, 400);
    }

    const email = syntheticEmail(handle);

    const { data: created, error: authError } = await admin.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      app_metadata: { role: "team" },
    });

    if (authError || !created.user) {
      return json({ error: "auth_user_failed", detail: authError?.message }, 400);
    }

    const { data: team, error: teamError } = await admin
      .from("teams")
      .insert({
        event_id: eventId,
        name,
        login_name: handle,
        login_email: email,
        auth_uid: created.user.id,
        color,
      })
      .select("id, event_id, name, login_name, login_email, color")
      .single();

    if (teamError) {
      await admin.auth.admin.deleteUser(created.user.id);
      const code = teamError.code === "23505" ? "team_exists" : "team_insert_failed";
      return json({ error: code, detail: teamError.message }, 400);
    }

    return json({ team });
  }

  if (action === "reset_team_password") {
    const teamId = String(body.team_id ?? "");
    const password = String(body.password ?? "");
    if (!teamId || password.length < 6) {
      return json({ error: "invalid_input" }, 400);
    }

    const { data: team, error: findError } = await admin
      .from("teams")
      .select("auth_uid")
      .eq("id", teamId)
      .single();

    if (findError || !team) {
      return json({ error: "team_not_found" }, 404);
    }

    const { error } = await admin.auth.admin.updateUserById(team.auth_uid, {
      password,
    });
    if (error) {
      return json({ error: "password_update_failed", detail: error.message }, 400);
    }
    return json({ ok: true });
  }

  if (action === "update_team") {
    const teamId = String(body.team_id ?? "");
    const name = String(body.name ?? "").trim();
    const color = String(body.color ?? "");
    if (!teamId || !name || !/^#[0-9a-fA-F]{6}$/.test(color)) {
      return json({ error: "invalid_input" }, 400);
    }

    const { data: team, error: findError } = await admin
      .from("teams")
      .select("id, name")
      .eq("id", teamId)
      .single();

    if (findError || !team) {
      return json({ error: "team_not_found" }, 404);
    }

    const { data: updated, error: updateError } = await admin
      .from("teams")
      .update({
        name,
        login_name: normalizeHandle(name),
        color,
      })
      .eq("id", teamId)
      .select("id, event_id, name, login_name, login_email, color")
      .single();

    if (updateError) {
      const code = updateError.code === "23505"
        ? "team_exists"
        : "team_update_failed";
      return json({ error: code, detail: updateError.message }, 400);
    }

    await admin.from("audit_log").insert({
      actor_uid: user.id,
      action: "admin.update_team",
      payload: {
        team_id: teamId,
        previous_name: team.name,
        name,
        color,
      },
    });

    return json({ team: updated });
  }

  if (action === "delete_team") {
    const teamId = String(body.team_id ?? "");
    const confirm = String(body.confirm ?? "").trim();
    if (!teamId || !confirm) {
      return json({ error: "invalid_input" }, 400);
    }

    const { data: team, error: findError } = await admin
      .from("teams")
      .select("id, name, auth_uid")
      .eq("id", teamId)
      .single();

    if (findError || !team) {
      return json({ error: "team_not_found" }, 404);
    }

    if (confirm !== team.name) {
      return json({ error: "confirm_mismatch" }, 400);
    }

    // End any live sabotage first so its blackout rows are removed by the
    // normal cancel path before the team cascade runs.
    const { data: active } = await admin
      .from("sabotages")
      .select("id")
      .eq("imposter_team_id", teamId)
      .eq("state", "active");

    for (const sabotage of active ?? []) {
      await caller.rpc("rpc_admin_cancel_sabotage", {
        p_sabotage_id: sabotage.id,
        p_reason: "Team deleted",
      });
    }

    const { error: deleteError } = await admin.auth.admin.deleteUser(
      team.auth_uid,
    );
    if (deleteError) {
      return json(
        { error: "team_delete_failed", detail: deleteError.message },
        400,
      );
    }

    // The auth-user cascade removes the team and its child rows; this delete
    // is a no-op safeguard if the row was already gone.
    await admin.from("teams").delete().eq("id", teamId);

    await admin.from("audit_log").insert({
      actor_uid: user.id,
      action: "admin.delete_team",
      payload: { team_id: teamId, name: team.name },
    });

    return json({ ok: true });
  }

  return json({ error: "unknown_action" }, 400);
});
