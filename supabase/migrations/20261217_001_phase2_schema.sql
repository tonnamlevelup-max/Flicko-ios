-- Flicko Phase 2: profiles, videos, likes, saves, follows, comments + RLS + age gate (13+)
-- รันซ้ำได้ (idempotent) บน Supabase SQL Editor

-- ---------- Tables ----------

create table if not exists public.profiles (
  id uuid primary key,
  username text not null unique check (username ~ '^[a-z0-9._]{2,24}$'),
  display_name text not null default '' check (char_length(display_name) <= 40),
  bio text not null default '' check (char_length(bio) <= 80),
  avatar_hue double precision not null default 0.6,
  avatar_url text,
  onboarded boolean not null default false,
  is_verified boolean not null default false,
  is_demo boolean not null default false,
  base_follower_count integer not null default 0,
  base_following_count integer not null default 0,
  base_like_count integer not null default 0,
  created_at timestamptz not null default now()
);

-- วันเกิดเก็บแยก อ่านได้เฉพาะเจ้าของ
create table if not exists public.user_private (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  birth_date date,
  updated_at timestamptz not null default now()
);

create table if not exists public.videos (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  video_url text not null,
  thumbnail_url text,
  caption text not null default '' check (char_length(caption) <= 2200),
  sound_title text not null default 'original sound',
  sound_artist text not null default '',
  sound_hue double precision not null default 0.1,
  base_like_count integer not null default 0,
  base_save_count integer not null default 0,
  share_count integer not null default 0,
  view_count integer not null default 0,
  is_hidden boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists videos_author_idx on public.videos(author_id, created_at desc);
create index if not exists videos_created_idx on public.videos(created_at desc);

create table if not exists public.likes (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  video_id uuid not null references public.videos(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, video_id)
);
create index if not exists likes_video_idx on public.likes(video_id);

create table if not exists public.saves (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  video_id uuid not null references public.videos(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, video_id)
);
create index if not exists saves_video_idx on public.saves(video_id);

create table if not exists public.follows (
  follower_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  followee_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, followee_id),
  check (follower_id <> followee_id)
);
create index if not exists follows_followee_idx on public.follows(followee_id);

create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(),
  video_id uuid not null references public.videos(id) on delete cascade,
  author_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  parent_id uuid references public.comments(id) on delete cascade,
  text text not null check (char_length(text) between 1 and 500),
  base_like_count integer not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists comments_video_idx on public.comments(video_id, created_at);
create index if not exists comments_author_idx on public.comments(author_id);
create index if not exists comments_parent_idx on public.comments(parent_id);

create table if not exists public.comment_likes (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  comment_id uuid not null references public.comments(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, comment_id)
);
create index if not exists comment_likes_comment_idx on public.comment_likes(comment_id);

-- ---------- Helpers ----------

create or replace function public.is_onboarded()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select p.onboarded from public.profiles p where p.id = auth.uid()), false);
$$;

-- ---------- New user trigger (age gate) ----------

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  wanted text := lower(coalesce(meta->>'username', ''));
  bdate date := nullif(meta->>'birth_date', '')::date;
  uname text;
  dname text;
begin
  if bdate is not null and bdate > (current_date - interval '13 years')::date then
    raise exception 'FLICKO_UNDER_13';
  end if;

  if wanted ~ '^[a-z0-9._]{2,24}$'
     and not exists (select 1 from public.profiles p where p.username = wanted) then
    uname := wanted;
  else
    uname := 'user' || substr(replace(new.id::text, '-', ''), 1, 8);
  end if;

  dname := left(coalesce(nullif(meta->>'display_name', ''), nullif(meta->>'full_name', ''),
                         nullif(meta->>'name', ''), uname), 40);

  insert into public.profiles (id, username, display_name, avatar_hue, onboarded)
  values (new.id, uname, dname, random(), bdate is not null and uname = wanted)
  on conflict (id) do nothing;

  insert into public.user_private (user_id, birth_date)
  values (new.id, bdate)
  on conflict (user_id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ลบบัญชี = ลบโปรไฟล์และข้อมูลทั้งหมด
create or replace function public.handle_deleted_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.profiles where id = old.id;
  return old;
end;
$$;

drop trigger if exists on_auth_user_deleted on auth.users;
create trigger on_auth_user_deleted
  after delete on auth.users
  for each row execute function public.handle_deleted_user();

-- ---------- Onboarding RPC (ใช้ตอนล็อกอิน Google ครั้งแรก) ----------

create or replace function public.complete_onboarding(p_username text, p_display_name text, p_birth_date date)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  uname text := lower(trim(p_username));
begin
  if uid is null then
    raise exception 'FLICKO_NOT_SIGNED_IN';
  end if;
  if p_birth_date is null or p_birth_date > (current_date - interval '13 years')::date then
    raise exception 'FLICKO_UNDER_13';
  end if;
  if uname !~ '^[a-z0-9._]{2,24}$' then
    raise exception 'FLICKO_USERNAME_INVALID';
  end if;
  if exists (select 1 from public.profiles p where p.username = uname and p.id <> uid) then
    raise exception 'FLICKO_USERNAME_TAKEN';
  end if;

  update public.profiles
     set username = uname,
         display_name = left(coalesce(nullif(trim(p_display_name), ''), uname), 40),
         onboarded = true
   where id = uid;

  insert into public.user_private (user_id, birth_date, updated_at)
  values (uid, p_birth_date, now())
  on conflict (user_id) do update set birth_date = excluded.birth_date, updated_at = now();
end;
$$;

revoke all on function public.complete_onboarding(text, text, date) from public, anon;
grant execute on function public.complete_onboarding(text, text, date) to authenticated;
revoke all on function public.is_onboarded() from public, anon;
grant execute on function public.is_onboarded() to authenticated;
revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.handle_deleted_user() from public, anon, authenticated;

-- ---------- Row Level Security ----------

alter table public.profiles enable row level security;
alter table public.user_private enable row level security;
alter table public.videos enable row level security;
alter table public.likes enable row level security;
alter table public.saves enable row level security;
alter table public.follows enable row level security;
alter table public.comments enable row level security;
alter table public.comment_likes enable row level security;

-- ผู้ใช้แก้ได้เฉพาะคอลัมน์ที่อนุญาต (แก้ onboarded / is_verified / ยอดฐาน ไม่ได้)
revoke insert, update, delete on public.profiles from anon, authenticated;
grant update (username, display_name, bio, avatar_hue, avatar_url) on public.profiles to authenticated;
revoke all on public.user_private from anon;
revoke insert, update, delete on public.user_private from authenticated;
revoke update on public.videos from anon, authenticated;
grant update (caption) on public.videos to authenticated;
revoke update on public.comments from anon, authenticated;

drop policy if exists "profiles readable" on public.profiles;
create policy "profiles readable" on public.profiles
  for select to authenticated using (true);
drop policy if exists "profiles update own" on public.profiles;
create policy "profiles update own" on public.profiles
  for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

drop policy if exists "private read own" on public.user_private;
create policy "private read own" on public.user_private
  for select to authenticated using (user_id = (select auth.uid()));

drop policy if exists "videos readable" on public.videos;
create policy "videos readable" on public.videos
  for select to authenticated using (not is_hidden or author_id = (select auth.uid()));
drop policy if exists "videos insert own" on public.videos;
create policy "videos insert own" on public.videos
  for insert to authenticated with check (author_id = (select auth.uid()) and public.is_onboarded());
drop policy if exists "videos update own" on public.videos;
create policy "videos update own" on public.videos
  for update to authenticated using (author_id = (select auth.uid())) with check (author_id = (select auth.uid()));
drop policy if exists "videos delete own" on public.videos;
create policy "videos delete own" on public.videos
  for delete to authenticated using (author_id = (select auth.uid()));

drop policy if exists "likes readable" on public.likes;
create policy "likes readable" on public.likes
  for select to authenticated using (true);
drop policy if exists "likes insert own" on public.likes;
create policy "likes insert own" on public.likes
  for insert to authenticated with check (user_id = (select auth.uid()) and public.is_onboarded());
drop policy if exists "likes delete own" on public.likes;
create policy "likes delete own" on public.likes
  for delete to authenticated using (user_id = (select auth.uid()));

drop policy if exists "saves read own" on public.saves;
create policy "saves read own" on public.saves
  for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "saves insert own" on public.saves;
create policy "saves insert own" on public.saves
  for insert to authenticated with check (user_id = (select auth.uid()) and public.is_onboarded());
drop policy if exists "saves delete own" on public.saves;
create policy "saves delete own" on public.saves
  for delete to authenticated using (user_id = (select auth.uid()));

drop policy if exists "follows readable" on public.follows;
create policy "follows readable" on public.follows
  for select to authenticated using (true);
drop policy if exists "follows insert own" on public.follows;
create policy "follows insert own" on public.follows
  for insert to authenticated with check (follower_id = (select auth.uid()) and public.is_onboarded());
drop policy if exists "follows delete own" on public.follows;
create policy "follows delete own" on public.follows
  for delete to authenticated using (follower_id = (select auth.uid()));

drop policy if exists "comments readable" on public.comments;
create policy "comments readable" on public.comments
  for select to authenticated using (true);
drop policy if exists "comments insert own" on public.comments;
create policy "comments insert own" on public.comments
  for insert to authenticated with check (author_id = (select auth.uid()) and public.is_onboarded());
drop policy if exists "comments delete own" on public.comments;
create policy "comments delete own" on public.comments
  for delete to authenticated using (author_id = (select auth.uid()));

drop policy if exists "comment likes readable" on public.comment_likes;
create policy "comment likes readable" on public.comment_likes
  for select to authenticated using (true);
drop policy if exists "comment likes insert own" on public.comment_likes;
create policy "comment likes insert own" on public.comment_likes
  for insert to authenticated with check (user_id = (select auth.uid()) and public.is_onboarded());
drop policy if exists "comment likes delete own" on public.comment_likes;
create policy "comment likes delete own" on public.comment_likes
  for delete to authenticated using (user_id = (select auth.uid()));

-- ---------- Views (security_invoker = ใช้ RLS ของผู้เรียก) ----------

create or replace view public.video_feed with (security_invoker = true) as
select
  v.id,
  v.author_id,
  v.video_url,
  v.thumbnail_url,
  v.caption,
  v.sound_title,
  v.sound_artist,
  v.sound_hue,
  v.share_count,
  v.view_count,
  v.created_at,
  p.username as author_username,
  p.display_name as author_display_name,
  p.avatar_hue as author_avatar_hue,
  p.avatar_url as author_avatar_url,
  p.is_verified as author_is_verified,
  v.base_like_count + (select count(*) from public.likes l where l.video_id = v.id)::int as like_count,
  v.base_save_count + (select count(*) from public.saves s where s.video_id = v.id)::int as save_count,
  (select count(*) from public.comments c where c.video_id = v.id)::int as comment_count,
  exists (select 1 from public.likes l where l.video_id = v.id and l.user_id = (select auth.uid())) as liked_by_me,
  exists (select 1 from public.saves s where s.video_id = v.id and s.user_id = (select auth.uid())) as saved_by_me,
  exists (select 1 from public.follows f where f.followee_id = v.author_id and f.follower_id = (select auth.uid())) as following_author
from public.videos v
join public.profiles p on p.id = v.author_id
where not v.is_hidden;

create or replace view public.profile_stats with (security_invoker = true) as
select
  p.id,
  p.username,
  p.display_name,
  p.bio,
  p.avatar_hue,
  p.avatar_url,
  p.is_verified,
  p.onboarded,
  p.created_at,
  p.base_follower_count + (select count(*) from public.follows f where f.followee_id = p.id)::int as follower_count,
  p.base_following_count + (select count(*) from public.follows f where f.follower_id = p.id)::int as following_count,
  p.base_like_count + (select count(*) from public.likes l join public.videos v on v.id = l.video_id where v.author_id = p.id)::int as like_count,
  exists (select 1 from public.follows f where f.followee_id = p.id and f.follower_id = (select auth.uid())) as followed_by_me
from public.profiles p;

create or replace view public.comment_feed with (security_invoker = true) as
select
  c.id,
  c.video_id,
  c.author_id,
  c.parent_id,
  c.text,
  c.created_at,
  p.username as author_username,
  p.display_name as author_display_name,
  p.avatar_hue as author_avatar_hue,
  c.base_like_count + (select count(*) from public.comment_likes cl where cl.comment_id = c.id)::int as like_count,
  exists (select 1 from public.comment_likes cl where cl.comment_id = c.id and cl.user_id = (select auth.uid())) as liked_by_me
from public.comments c
join public.profiles p on p.id = c.author_id;

revoke all on public.video_feed, public.profile_stats, public.comment_feed from anon;
grant select on public.video_feed, public.profile_stats, public.comment_feed to authenticated;
