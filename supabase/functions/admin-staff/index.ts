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

function normalizeEmail(value: string) {
  return value.trim().toLowerCase();
}

function syntheticEmail(displayName: string) {
  const slug = displayName
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 24) || "volunteer";
  const suffix = crypto.randomUUID().slice(0, 8);
  return `${slug}-${suffix}@staff.taskops.example`;
}

function generatedPassword() {
  const alphabet =
    "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";
  const bytes = crypto.getRandomValues(new Uint8Array(14));
  return Array.from(bytes, (byte) => alphabet[byte % alphabet.length]).join("");
}

function validEmail(value: string) {
  return /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(value);
}

// The generated database types are not checked in, so keep the service client
// loosely typed at the call boundary instead of inferring an empty schema.
// deno-lint-ignore no-explicit-any
type AdminClient = any;

type CreateInput = {
  event_id?: unknown;
  display_name?: unknown;
  station_id?: unknown;
  email?: unknown;
  password?: unknown;
};

async function createVolunteer(
  admin: AdminClient,
  actorUid: string,
  input: CreateInput,
) {
  const eventId = String(input.event_id ?? "");
  const displayName = String(input.display_name ?? "").trim();
  const stationId = String(input.station_id ?? "");
  const rawEmail = String(input.email ?? "").trim();
  const email = rawEmail ? normalizeEmail(rawEmail) : "";
  const customPassword = String(input.password ?? "").trim();

  if (!eventId || !displayName || !stationId) {
    return { status: 400, body: { error: "invalid_input" } };
  }
  if (email && !validEmail(email)) {
    return { status: 400, body: { error: "invalid_email" } };
  }
  if (customPassword && customPassword.length < 8) {
    return { status: 400, body: { error: "invalid_password" } };
  }

  const { data: event, error: eventError } = await admin
    .from("events")
    .select("id")
    .eq("id", eventId)
    .maybeSingle();

  if (eventError) {
    return { status: 500, body: { error: "event_lookup_failed" } };
  }
  if (!event) {
    return { status: 404, body: { error: "event_not_found" } };
  }

  const { data: station, error: stationError } = await admin
    .from("stations")
    .select("id, event_id, name")
    .eq("id", stationId)
    .maybeSingle();

  if (stationError) {
    return { status: 500, body: { error: "station_lookup_failed" } };
  }
  if (!station || station.event_id !== eventId) {
    return { status: 400, body: { error: "station_not_found" } };
  }

  const loginEmail = email || syntheticEmail(displayName);
  const password = customPassword || generatedPassword();

  const { data: created, error: authError } = await admin.auth.admin.createUser({
    email: loginEmail,
    password,
    email_confirm: true,
    app_metadata: { role: "volunteer" },
    user_metadata: { display_name: displayName },
  });

  if (authError || !created.user) {
    const duplicate = authError?.message?.toLowerCase().includes("already");
    return {
      status: 400,
      body: {
        error: duplicate ? "email_exists" : "auth_user_failed",
        detail: authError?.message,
      },
    };
  }

  const { data: staff, error: staffError } = await admin
    .from("staff")
    .insert({
      auth_uid: created.user.id,
      role: "volunteer",
      station_id: station.id,
      display_name: displayName,
      active: true,
    })
    .select("id, auth_uid, display_name, role, station_id, active, created_at")
    .single();

  if (staffError || !staff) {
    await admin.auth.admin.deleteUser(created.user.id);
    return {
      status: 400,
      body: { error: "staff_insert_failed", detail: staffError?.message },
    };
  }

  const { error: auditError } = await admin.from("audit_log").insert({
    actor_uid: actorUid,
    action: "admin.create_volunteer",
    payload: {
      staff_id: staff.id,
      event_id: eventId,
      station_id: station.id,
      display_name: displayName,
      email: loginEmail,
      active: true,
    },
  });

  if (auditError) {
    // The volunteer exists; report success and let the audit alert surface
    // the failed write rather than making the admin repeat the auth create.
    console.error("admin-staff audit failed", auditError.message);
  }

  return {
    status: 200,
    body: {
      staff: {
        ...staff,
        email: loginEmail,
        station_name: station.name,
      },
      email: loginEmail,
      password,
    },
  };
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
  if (!adminRow || !adminRow.active || adminRow.role !== "admin") {
    return json({ error: "not_admin" }, 403);
  }

  const body = await req.json().catch(() => ({}));
  const action = String(body.action ?? "");

  if (action === "create_volunteer") {
    const result = await createVolunteer(admin, user.id, body);
    return json(result.body, result.status);
  }

  if (action === "bulk_create_volunteers") {
    const volunteers = Array.isArray(body.volunteers) ? body.volunteers : null;
    if (!volunteers || volunteers.length === 0 || volunteers.length > 50) {
      return json({ error: "invalid_input" }, 400);
    }

    const created: unknown[] = [];
    const failed: unknown[] = [];

    for (let index = 0; index < volunteers.length; index += 1) {
      const input = volunteers[index];
      const result = await createVolunteer(admin, user.id, {
        ...input,
        event_id: body.event_id,
      });

      if (result.status === 200) {
        const payload = result.body as Record<string, unknown>;
        created.push({
          index,
          staff: payload.staff,
          password: payload.password,
          email: payload.email,
        });
      } else {
        const payload = result.body as Record<string, unknown>;
        failed.push({
          index,
          display_name: String(input?.display_name ?? ""),
          error: payload.error,
        });
      }
    }

    return json({ created, failed });
  }

  if (action === "reset_volunteer_password") {
    const staffId = String(body.staff_id ?? "");
    if (!staffId) {
      return json({ error: "invalid_input" }, 400);
    }

    const { data: volunteer, error: volunteerError } = await admin
      .from("staff")
      .select("id, auth_uid, role, display_name, station_id, active")
      .eq("id", staffId)
      .maybeSingle();

    if (volunteerError) {
      return json({ error: "staff_lookup_failed" }, 500);
    }
    if (!volunteer || volunteer.role !== "volunteer") {
      return json({ error: "staff_not_found" }, 404);
    }

    const password = generatedPassword();
    const { error } = await admin.auth.admin.updateUserById(
      volunteer.auth_uid,
      { password },
    );

    if (error) {
      return json({ error: "password_update_failed", detail: error.message }, 400);
    }

    const { error: auditError } = await admin.from("audit_log").insert({
      actor_uid: user.id,
      action: "admin.reset_volunteer_password",
      payload: {
        staff_id: volunteer.id,
        display_name: volunteer.display_name,
        station_id: volunteer.station_id,
      },
    });

    if (auditError) {
      console.error("admin-staff audit failed", auditError.message);
    }

    return json({
      staff_id: volunteer.id,
      display_name: volunteer.display_name,
      password,
    });
  }

  if (action === "delete_volunteer") {
    const staffId = String(body.staff_id ?? "");
    if (!staffId) {
      return json({ error: "invalid_input" }, 400);
    }

    const { data: volunteer, error: volunteerError } = await admin
      .from("staff")
      .select("id, auth_uid, role, display_name, station_id, active")
      .eq("id", staffId)
      .maybeSingle();

    if (volunteerError) {
      return json({ error: "staff_lookup_failed" }, 500);
    }
    if (!volunteer) {
      return json({ error: "staff_not_found" }, 404);
    }
    if (volunteer.role !== "volunteer") {
      return json({ error: "staff_delete_forbidden" }, 400);
    }

    // Deleting the auth user also cascades the staff row. A missing auth user
    // is treated as already deleted; the staff cleanup below still runs.
    const { error: authError } = await admin.auth.admin.deleteUser(
      volunteer.auth_uid,
    );
    if (authError && !authError.message.toLowerCase().includes("not found")) {
      return json({ error: "auth_delete_failed", detail: authError.message }, 400);
    }

    const { error: staffError } = await admin
      .from("staff")
      .delete()
      .eq("id", staffId);

    if (staffError) {
      return json({ error: "staff_delete_failed", detail: staffError.message }, 500);
    }

    const { error: auditError } = await admin.from("audit_log").insert({
      actor_uid: user.id,
      action: "admin.delete_volunteer",
      payload: {
        staff_id: volunteer.id,
        auth_uid: volunteer.auth_uid,
        display_name: volunteer.display_name,
        station_id: volunteer.station_id,
      },
    });

    if (auditError) {
      console.error("admin-staff audit failed", auditError.message);
    }

    return json({
      deleted: true,
      staff_id: volunteer.id,
      display_name: volunteer.display_name,
    });
  }

  return json({ error: "unknown_action" }, 400);
});
