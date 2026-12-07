-- 0051 - three seeded admin logins
-- Requested demo credentials: three admin staff accounts, all using
-- TaskOpsAdmin2026!. This is a shared test credential and must be rotated or
-- removed before a public/production run.
--
-- Emails:
--   admin@taskops.com
--   admin2@taskops.com
--   admin3@taskops.com

do $$
declare
  v_emails text[] := array[
    'admin@taskops.com',
    'admin2@taskops.com',
    'admin3@taskops.com'
  ];
  v_names text[] := array['Admin 1', 'Admin 2', 'Admin 3'];
  v_email text;
  v_name text;
  v_uid uuid;
  v_password text := 'TaskOpsAdmin2026!';
  v_index integer;
begin
  for v_index in 1..array_length(v_emails, 1) loop
    v_email := v_emails[v_index];
    v_name := v_names[v_index];

    select id into v_uid from auth.users where email = v_email;

    if v_uid is null then
      v_uid := gen_random_uuid();

      insert into auth.users (
        instance_id, id, aud, role, email, encrypted_password,
        email_confirmed_at, confirmation_token, recovery_token,
        email_change_token_new, email_change,
        raw_app_meta_data, raw_user_meta_data,
        created_at, updated_at
      ) values (
        '00000000-0000-0000-0000-000000000000',
        v_uid,
        'authenticated',
        'authenticated',
        v_email,
        extensions.crypt(v_password, extensions.gen_salt('bf')),
        now(),
        '',
        '',
        '',
        '',
        '{"role":"admin","provider":"email","providers":["email"]}'::jsonb,
        '{"email_verified":true}'::jsonb,
        now(),
        now()
      );
    else
      update auth.users
      set encrypted_password = extensions.crypt(
            v_password,
            extensions.gen_salt('bf')
          ),
          email_confirmed_at = coalesce(email_confirmed_at, now()),
          raw_app_meta_data =
            coalesce(raw_app_meta_data, '{}'::jsonb)
            || '{"role":"admin","provider":"email","providers":["email"]}'::jsonb,
          raw_user_meta_data =
            coalesce(raw_user_meta_data, '{}'::jsonb)
            || '{"email_verified":true}'::jsonb,
          updated_at = now()
      where id = v_uid;
    end if;

    if not exists (
      select 1
      from auth.identities
      where user_id = v_uid and provider = 'email'
    ) then
      insert into auth.identities (
        id, user_id, identity_data, provider, provider_id,
        last_sign_in_at, created_at, updated_at
      ) values (
        gen_random_uuid(),
        v_uid,
        jsonb_build_object(
          'sub', v_uid::text,
          'email', v_email,
          'email_verified', true,
          'phone_verified', false
        ),
        'email',
        v_uid::text,
        now(),
        now(),
        now()
      );
    end if;

    insert into public.staff (
      auth_uid, role, station_id, display_name, active
    ) values (
      v_uid, 'admin'::public.staff_role, null, v_name, true
    )
    on conflict (auth_uid) do update set
      role = 'admin',
      station_id = null,
      display_name = excluded.display_name,
      active = true;
  end loop;
end;
$$;
