-- Security audit & verifikasi pengajuan toko: lengkapi data usaha, penanggung jawab,
-- dokumen legal, dan validasi server-side agar admin dapat meninjau secara menyeluruh.
-- Aman dijalankan ulang di Supabase SQL Editor.

alter table public.store_applications
  add column if not exists owner_legal_name text not null default '',
  add column if not exists operating_hours text not null default '',
  add column if not exists social_link text not null default '',
  add column if not exists doc_type text not null default 'nib',
  add column if not exists doc_number text not null default '',
  add column if not exists proof_notes text not null default '',
  add column if not exists truth_declared boolean not null default false;

alter table public.store_applications
  drop constraint if exists store_applications_doc_type_check;
alter table public.store_applications
  add constraint store_applications_doc_type_check
  check (doc_type in ('nib', 'sku', 'ktp_outlet', 'lainnya'));

alter table public.store_applications
  drop constraint if exists store_applications_owner_legal_len;
alter table public.store_applications
  add constraint store_applications_owner_legal_len
  check (char_length(owner_legal_name) <= 80);

alter table public.store_applications
  drop constraint if exists store_applications_doc_number_len;
alter table public.store_applications
  add constraint store_applications_doc_number_len
  check (char_length(doc_number) <= 60);

alter table public.store_applications
  drop constraint if exists store_applications_hours_len;
alter table public.store_applications
  add constraint store_applications_hours_len
  check (char_length(operating_hours) <= 80);

alter table public.store_applications
  drop constraint if exists store_applications_social_len;
alter table public.store_applications
  add constraint store_applications_social_len
  check (char_length(social_link) <= 160);

alter table public.store_applications
  drop constraint if exists store_applications_proof_notes_len;
alter table public.store_applications
  add constraint store_applications_proof_notes_len
  check (char_length(proof_notes) <= 500);

-- Pastikan kolom baru boleh diisi pengaju saat INSERT, tetap blokir status/review_by/store_id.
revoke insert on public.store_applications from authenticated;
grant insert (
  store_name,
  category,
  address,
  lat,
  lng,
  contact,
  relation,
  note,
  post_id,
  owner_legal_name,
  operating_hours,
  social_link,
  doc_type,
  doc_number,
  proof_notes,
  truth_declared
) on public.store_applications to authenticated;

-- Hardening RLS: pengajuan baru wajib menyatakan kebenaran data & mengisi verifikasi dasar.
drop policy if exists applications_insert_self on public.store_applications;
create policy applications_insert_self on public.store_applications
  for insert to authenticated
  with check (
    applicant_id = (select auth.uid())
    and status = 'menunggu'
    and truth_declared = true
    and char_length(trim(store_name)) >= 2
    and char_length(trim(address)) >= 10
    and char_length(trim(contact)) >= 8
    and char_length(trim(owner_legal_name)) >= 3
    and char_length(trim(operating_hours)) >= 3
    and char_length(trim(doc_number)) >= 4
  );

-- Perbarui review_store_application dengan validasi audit keamanan & alasan penolakan jelas.
create or replace function public.review_store_application(
  p_application uuid, p_approve boolean, p_reason text default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  app public.store_applications;
  new_store uuid;
begin
  if not public.is_admin() then
    raise exception 'Hanya admin yang bisa meninjau pengajuan.';
  end if;
  select * into app from public.store_applications where id = p_application for update;
  if not found then
    raise exception 'Pengajuan tidak ditemukan.';
  end if;
  if app.status <> 'menunggu' then
    raise exception 'Pengajuan ini sudah diproses.';
  end if;
  if app.applicant_id = me then
    raise exception 'Tidak bisa meninjau pengajuan sendiri.';
  end if;

  if p_approve then
    if not app.truth_declared then
      raise exception 'Pengajuan belum memiliki pernyataan keaslian data.';
    end if;
    insert into public.stores (
      owner_id,
      application_id,
      name,
      category,
      address,
      lat,
      lng,
      contact,
      description
    )
    values (
      app.applicant_id,
      app.id,
      app.store_name,
      app.category,
      app.address,
      app.lat,
      app.lng,
      app.contact,
      left(coalesce(nullif(trim(app.proof_notes), ''), trim(app.note)), 500)
    )
    returning id into new_store;

    update public.store_applications
      set status = 'disetujui',
          store_id = new_store,
          reviewed_by = me,
          reviewed_at = now()
      where id = app.id;

    if app.post_id is not null then
      update public.posts set store_id = new_store where id = app.post_id and store_id is null;
    end if;
    return new_store;
  end if;

  if char_length(coalesce(trim(p_reason), '')) < 10 then
    raise exception 'Tulis alasan penolakan minimal 10 karakter agar jelas bagi pengaju.';
  end if;

  update public.store_applications
    set status = 'ditolak',
        reject_reason = trim(p_reason),
        reviewed_by = me,
        reviewed_at = now()
    where id = app.id;
  return null;
end;
$$;
