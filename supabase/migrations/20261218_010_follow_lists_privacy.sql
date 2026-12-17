-- Flicko: รายชื่อผู้ติดตาม / กำลังติดตาม + ตั้งค่าซ่อนรายชื่อ
-- ค่าเริ่มต้น: คนอื่นดูรายชื่อได้ ปิดได้ในหน้าตั้งค่า (ตัวเลขยังเห็นเสมอ)

alter table public.profiles add column if not exists show_following boolean not null default true;
alter table public.profiles add column if not exists show_followers boolean not null default true;

-- นับผู้ติดตามได้โดยไม่ต้องเปิดให้อ่านตาราง follows ทั้งหมด
create or replace function public.count_followers(p_user uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer from public.follows f where f.followee_id = p_user;
$$;

create or replace function public.count_following(p_user uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer from public.follows f where f.follower_id = p_user;
$$;
revoke all on function public.count_followers(uuid) from public, anon;
revoke all on function public.count_following(uuid) from public, anon;
grant execute on function public.count_followers(uuid) to authenticated;
grant execute on function public.count_following(uuid) to authenticated;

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
  p.base_follower_count + public.count_followers(p.id) as follower_count,
  p.base_following_count + public.count_following(p.id) as following_count,
  p.base_like_count + (
    select count(*) from public.likes l join public.videos v on v.id = l.video_id where v.author_id = p.id
  )::integer as like_count,
  exists (
    select 1 from public.follows f where f.followee_id = p.id and f.follower_id = (select auth.uid())
  ) as followed_by_me,
  exists (
    select 1 from public.blocks b where b.blocker_id = (select auth.uid()) and b.blocked_id = p.id
  ) as blocked_by_me,
  p.show_following,
  p.show_followers
from public.profiles p;

-- อ่านตาราง follows ได้เฉพาะแถวที่เกี่ยวกับตัวเอง (รายชื่อของคนอื่นต้องผ่าน follow_list)
drop policy if exists "follows readable" on public.follows;
drop policy if exists "follows readable own" on public.follows;
create policy "follows readable own" on public.follows
  for select to authenticated
  using (follower_id = (select auth.uid()) or followee_id = (select auth.uid()));

-- รายชื่อ p_kind = 'followers' | 'following' ของ p_user
-- เจ้าของดูของตัวเองได้เสมอ คนอื่นดูได้เมื่อเจ้าของเปิดไว้ และไม่ได้บล็อกกัน
create or replace function public.follow_list(p_user uuid, p_kind text)
returns table (
  id uuid,
  username text,
  display_name text,
  avatar_hue double precision,
  avatar_url text,
  is_verified boolean,
  followed_by_me boolean,
  followed_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  allowed boolean;
begin
  if me is null then
    raise exception 'FLICKO_NOT_SIGNED_IN';
  end if;
  if p_kind not in ('followers', 'following') then
    raise exception 'FLICKO_BAD_ACTION';
  end if;
  if p_user <> me then
    if public.is_blocked_between(p_user) then
      raise exception 'FLICKO_LIST_HIDDEN';
    end if;
    select case when p_kind = 'followers' then pr.show_followers else pr.show_following end
      into allowed
      from public.profiles pr
     where pr.id = p_user;
    if not coalesce(allowed, false) then
      raise exception 'FLICKO_LIST_HIDDEN';
    end if;
  end if;

  return query
  select
    p.id,
    p.username,
    p.display_name,
    p.avatar_hue,
    p.avatar_url,
    p.is_verified,
    exists (select 1 from public.follows f2 where f2.follower_id = me and f2.followee_id = p.id),
    f.created_at
  from public.follows f
  join public.profiles p
    on p.id = case when p_kind = 'followers' then f.follower_id else f.followee_id end
  where (case when p_kind = 'followers' then f.followee_id else f.follower_id end) = p_user
    and not p.is_banned
    and not public.is_blocked_between(p.id)
  order by f.created_at desc
  limit 500;
end;
$$;
revoke all on function public.follow_list(uuid, text) from public, anon;
grant execute on function public.follow_list(uuid, text) to authenticated;

-- ตั้งค่าซ่อน/แสดงรายชื่อของตัวเอง
create or replace function public.set_follow_privacy(p_show_following boolean, p_show_followers boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'FLICKO_NOT_SIGNED_IN';
  end if;
  update public.profiles
     set show_following = p_show_following,
         show_followers = p_show_followers
   where id = auth.uid();
end;
$$;
revoke all on function public.set_follow_privacy(boolean, boolean) from public, anon;
grant execute on function public.set_follow_privacy(boolean, boolean) to authenticated;
