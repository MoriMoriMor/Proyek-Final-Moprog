-- Akun admin bawaan untuk moderasi & verifikasi toko (admin@spots.id / admin123).
-- Aman dijalankan ulang di Supabase SQL Editor.

do $$
declare
  v_admin_id uuid;
begin
  select id into v_admin_id
  from auth.users
  where lower(email) = 'admin@spots.id'
  limit 1;

  if v_admin_id is null then
    v_admin_id := gen_random_uuid();

    insert into auth.users (
      instance_id,
      id,
      aud,
      role,
      email,
      encrypted_password,
      email_confirmed_at,
      raw_app_meta_data,
      raw_user_meta_data,
      created_at,
      updated_at,
      confirmation_token,
      email_change,
      email_change_token_new,
      recovery_token
    )
    values (
      '00000000-0000-0000-0000-000000000000',
      v_admin_id,
      'authenticated',
      'authenticated',
      'admin@spots.id',
      extensions.crypt('admin123', extensions.gen_salt('bf')),
      now(),
      '{"provider":"email","providers":["email"]}'::jsonb,
      '{"display_name":"Admin Spots"}'::jsonb,
      now(),
      now(),
      '',
      '',
      '',
      ''
    );

    insert into auth.identities (
      id,
      user_id,
      identity_data,
      provider,
      provider_id,
      last_sign_in_at,
      created_at,
      updated_at
    )
    values (
      gen_random_uuid(),
      v_admin_id,
      jsonb_build_object('sub', v_admin_id::text, 'email', 'admin@spots.id'),
      'email',
      v_admin_id::text,
      now(),
      now(),
      now()
    )
    on conflict do nothing;
  end if;

  insert into public.profiles (id, display_name, username)
  values (v_admin_id, 'Admin Spots', 'adminspots')
  on conflict (id) do nothing;

  insert into public.app_admins (user_id)
  values (v_admin_id)
  on conflict (user_id) do nothing;
end
$$;
