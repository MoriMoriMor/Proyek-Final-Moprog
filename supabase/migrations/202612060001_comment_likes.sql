-- Like komentar pada postingan, reels, dan destinasi.
-- Jalankan setelah 202611190001_places.sql. Aman dijalankan ulang.

create table if not exists public.comment_likes (
  user_id uuid not null references public.profiles(id) on delete cascade,
  comment_id uuid not null references public.comments(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, comment_id)
);

create index if not exists comment_likes_comment_idx
  on public.comment_likes (comment_id);

revoke all on public.comment_likes from anon, authenticated;
grant select on public.comment_likes to anon, authenticated;
grant insert, delete on public.comment_likes to authenticated;

alter table public.comment_likes enable row level security;

drop policy if exists comment_likes_read_all on public.comment_likes;
create policy comment_likes_read_all on public.comment_likes
  for select using (true);

drop policy if exists comment_likes_insert_self on public.comment_likes;
create policy comment_likes_insert_self on public.comment_likes
  for insert to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists comment_likes_delete_self on public.comment_likes;
create policy comment_likes_delete_self on public.comment_likes
  for delete to authenticated
  using (user_id = (select auth.uid()));
