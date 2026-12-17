-- Flicko Phase 3: ที่เก็บวิดีโอ + รายงาน / บล็อก / ซ่อนคลิป

-- ---------- Storage: bucket "videos" (อ่านได้สาธารณะ, อัปโหลดได้เฉพาะโฟลเดอร์ของตัวเอง) ----------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('videos', 'videos', true, 52428800, array['video/mp4', 'image/jpeg'])
on conflict (id) do update
  set public = true,
      file_size_limit = 52428800,
      allowed_mime_types = array['video/mp4', 'image/jpeg'];

drop policy if exists "flicko videos upload own folder" on storage.objects;
create policy "flicko videos upload own folder" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'videos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and public.is_onboarded()
  );

drop policy if exists "flicko videos delete own" on storage.objects;
create policy "flicko videos delete own" on storage.objects
  for delete to authenticated
  using (bucket_id = 'videos' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- คลิปใหม่ต้องชี้ไปที่ไฟล์ในโฟลเดอร์ของตัวเองเท่านั้น
drop policy if exists "videos insert own" on public.videos;
create policy "videos insert own" on public.videos
  for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and public.is_onboarded()
    and video_url like '%/storage/v1/object/public/videos/' || (select auth.uid())::text || '/%'
  );

-- ---------- Safety tables ----------

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  video_id uuid references public.videos(id) on delete set null,
  reported_user_id uuid references public.profiles(id) on delete set null,
  comment_id uuid references public.comments(id) on delete set null,
  reason text not null check (reason in ('spam', 'nudity', 'violence', 'harassment', 'hate', 'minor_safety', 'self_harm', 'other')),
  details text not null default '' check (char_length(details) <= 500),
  status text not null default 'open' check (status in ('open', 'reviewed', 'actioned', 'dismissed')),
  created_at timestamptz not null default now(),
  check (video_id is not null or reported_user_id is not null or comment_id is not null)
);
create index if not exists reports_video_idx on public.reports(video_id);
create index if not exists reports_status_idx on public.reports(status, created_at);

create table if not exists public.blocks (
  blocker_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
create index if not exists blocks_blocked_idx on public.blocks(blocked_id);

create table if not exists public.hidden_videos (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  video_id uuid not null references public.videos(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, video_id)
);

alter table public.reports enable row level security;
alter table public.blocks enable row level security;
alter table public.hidden_videos enable row level security;

grant select, insert on public.reports to authenticated;
grant select, insert, delete on public.blocks to authenticated;
grant select, insert, delete on public.hidden_videos to authenticated;

drop policy if exists "reports insert own" on public.reports;
create policy "reports insert own" on public.reports
  for insert to authenticated with check (reporter_id = (select auth.uid()));
drop policy if exists "reports read own" on public.reports;
create policy "reports read own" on public.reports
  for select to authenticated using (reporter_id = (select auth.uid()));

drop policy if exists "blocks read own" on public.blocks;
create policy "blocks read own" on public.blocks
  for select to authenticated using (blocker_id = (select auth.uid()));
drop policy if exists "blocks insert own" on public.blocks;
create policy "blocks insert own" on public.blocks
  for insert to authenticated with check (blocker_id = (select auth.uid()));
drop policy if exists "blocks delete own" on public.blocks;
create policy "blocks delete own" on public.blocks
  for delete to authenticated using (blocker_id = (select auth.uid()));

drop policy if exists "hidden read own" on public.hidden_videos;
create policy "hidden read own" on public.hidden_videos
  for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "hidden insert own" on public.hidden_videos;
create policy "hidden insert own" on public.hidden_videos
  for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "hidden delete own" on public.hidden_videos;
create policy "hidden delete own" on public.hidden_videos
  for delete to authenticated using (user_id = (select auth.uid()));

-- บล็อกกันทั้งสองทาง (เราบล็อกเขา หรือเขาบล็อกเรา) ต้องอ่านข้าม RLS จึงเป็น security definer
create or replace function public.is_blocked_between(other uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.blocks b
    where (b.blocker_id = auth.uid() and b.blocked_id = other)
       or (b.blocker_id = other and b.blocked_id = auth.uid())
  );
$$;
revoke all on function public.is_blocked_between(uuid) from public, anon;
grant execute on function public.is_blocked_between(uuid) to authenticated;

-- คลิปที่ถูกรายงานจากผู้ใช้ต่างกัน 5 คนขึ้นไป ถูกซ่อนอัตโนมัติรอตรวจ
create or replace function public.auto_hide_reported_video()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.video_id is not null and (
    select count(distinct r.reporter_id) from public.reports r
    where r.video_id = new.video_id and r.status = 'open'
  ) >= 5 then
    update public.videos set is_hidden = true where id = new.video_id;
  end if;
  return new;
end;
$$;
revoke all on function public.auto_hide_reported_video() from public, anon, authenticated;

drop trigger if exists on_report_created on public.reports;
create trigger on_report_created
  after insert on public.reports
  for each row execute function public.auto_hide_reported_video();

-- ---------- Views: กรองคนที่บล็อก + คลิปที่ซ่อน ----------

create or replace view public.video_feed with (security_invoker = true) as
select
  v.id, v.author_id, v.video_url, v.thumbnail_url, v.caption,
  v.sound_title, v.sound_artist, v.sound_hue, v.share_count, v.view_count, v.created_at,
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
where not v.is_hidden
  and not public.is_blocked_between(v.author_id)
  and not exists (
    select 1 from public.hidden_videos h where h.video_id = v.id and h.user_id = (select auth.uid())
  );

create or replace view public.profile_stats with (security_invoker = true) as
select
  p.id, p.username, p.display_name, p.bio, p.avatar_hue, p.avatar_url,
  p.is_verified, p.onboarded, p.created_at,
  p.base_follower_count + (select count(*) from public.follows f where f.followee_id = p.id)::int as follower_count,
  p.base_following_count + (select count(*) from public.follows f where f.follower_id = p.id)::int as following_count,
  p.base_like_count + (select count(*) from public.likes l join public.videos v on v.id = l.video_id where v.author_id = p.id)::int as like_count,
  exists (select 1 from public.follows f where f.followee_id = p.id and f.follower_id = (select auth.uid())) as followed_by_me,
  exists (select 1 from public.blocks b where b.blocker_id = (select auth.uid()) and b.blocked_id = p.id) as blocked_by_me
from public.profiles p;

create or replace view public.comment_feed with (security_invoker = true) as
select
  c.id, c.video_id, c.author_id, c.parent_id, c.text, c.created_at,
  p.username as author_username,
  p.display_name as author_display_name,
  p.avatar_hue as author_avatar_hue,
  c.base_like_count + (select count(*) from public.comment_likes cl where cl.comment_id = c.id)::int as like_count,
  exists (select 1 from public.comment_likes cl where cl.comment_id = c.id and cl.user_id = (select auth.uid())) as liked_by_me
from public.comments c
join public.profiles p on p.id = c.author_id
where not public.is_blocked_between(c.author_id);

grant select on public.video_feed, public.profile_stats, public.comment_feed to authenticated;
