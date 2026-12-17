-- Flicko Phase 6: รูปโปรไฟล์ + ระบบดูแลเนื้อหา (ผู้ดูแล)

-- ---------- รูปโปรไฟล์: bucket "avatars" (อ่านได้สาธารณะ อัปโหลดได้เฉพาะโฟลเดอร์ตัวเอง ไฟล์ละไม่เกิน 2 MB) ----------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 2097152, array['image/jpeg'])
on conflict (id) do update
  set public = true,
      file_size_limit = 2097152,
      allowed_mime_types = array['image/jpeg'];

drop policy if exists "flicko avatars upload own folder" on storage.objects;
create policy "flicko avatars upload own folder" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and public.is_onboarded()
  );

drop policy if exists "flicko avatars delete own" on storage.objects;
create policy "flicko avatars delete own" on storage.objects
  for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- ตั้ง/ลบรูปโปรไฟล์ (null = ลบ) ต้องเป็นไฟล์ในโฟลเดอร์ของตัวเองเท่านั้น
create or replace function public.set_my_avatar(p_url text)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'FLICKO_NOT_SIGNED_IN';
  end if;
  if p_url is not null and p_url not like '%/storage/v1/object/public/avatars/' || auth.uid()::text || '/%' then
    raise exception 'FLICKO_AVATAR_INVALID';
  end if;
  update public.profiles set avatar_url = p_url where id = auth.uid();
end;
$$;
revoke all on function public.set_my_avatar(text) from public, anon;
grant execute on function public.set_my_avatar(text) to authenticated;

-- กันตั้ง avatar_url เป็นลิงก์ภายนอกผ่าน update ตรงๆ
create or replace function public.check_avatar_url()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.avatar_url is distinct from old.avatar_url
     and new.avatar_url is not null
     and new.avatar_url not like '%/storage/v1/object/public/avatars/' || new.id::text || '/%' then
    raise exception 'FLICKO_AVATAR_INVALID';
  end if;
  return new;
end;
$$;
drop trigger if exists profiles_check_avatar on public.profiles;
create trigger profiles_check_avatar
  before update of avatar_url on public.profiles
  for each row execute function public.check_avatar_url();

-- ---------- ผู้ดูแล + แบน ----------

create table if not exists public.admins (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.admins enable row level security;
-- ไม่มี policy = อ่าน/แก้ตรงๆ ไม่ได้ ใช้ผ่านฟังก์ชันด้านล่างเท่านั้น
-- ตั้งผู้ดูแลใน SQL Editor: insert into public.admins (user_id) select id from public.profiles where username = 'ชื่อผู้ใช้';

alter table public.profiles add column if not exists is_banned boolean not null default false;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.admins a where a.user_id = auth.uid());
$$;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

-- คนที่ถูกแบนจะโพสต์/ไลก์/คอมเมนต์/ส่งข้อความไม่ได้ (ทุก policy ใช้ is_onboarded อยู่แล้ว)
create or replace function public.is_onboarded()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select p.onboarded and not p.is_banned from public.profiles p where p.id = auth.uid()), false);
$$;

-- รายการรายงานที่ยังไม่ได้จัดการ (เฉพาะผู้ดูแล)
create or replace function public.admin_report_queue()
returns table (
  report_id uuid,
  reason text,
  details text,
  created_at timestamptz,
  reporter_username text,
  video_id uuid,
  video_url text,
  video_thumbnail_url text,
  video_caption text,
  video_is_hidden boolean,
  video_report_count integer,
  target_user_id uuid,
  target_username text,
  target_is_banned boolean,
  comment_id uuid,
  comment_text text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'FLICKO_NOT_ADMIN';
  end if;
  return query
  select
    r.id,
    r.reason,
    r.details,
    r.created_at,
    rp.username,
    v.id,
    v.video_url,
    v.thumbnail_url,
    v.caption,
    v.is_hidden,
    (select count(distinct r2.reporter_id)::integer from public.reports r2
      where r2.video_id = r.video_id and r2.status = 'open'),
    coalesce(r.reported_user_id, v.author_id, c.author_id),
    tp.username,
    coalesce(tp.is_banned, false),
    c.id,
    c.text
  from public.reports r
  left join public.profiles rp on rp.id = r.reporter_id
  left join public.videos v on v.id = r.video_id
  left join public.comments c on c.id = r.comment_id
  left join public.profiles tp on tp.id = coalesce(r.reported_user_id, v.author_id, c.author_id)
  where r.status = 'open'
  order by r.created_at desc
  limit 200;
end;
$$;
revoke all on function public.admin_report_queue() from public, anon;
grant execute on function public.admin_report_queue() to authenticated;

-- จัดการรายงาน: dismiss | hide_video | restore_video | delete_comment | ban_user | unban_user
create or replace function public.admin_resolve_report(p_report uuid, p_action text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  rep public.reports%rowtype;
  target uuid;
begin
  if not public.is_admin() then
    raise exception 'FLICKO_NOT_ADMIN';
  end if;
  select * into rep from public.reports where id = p_report;
  if not found then
    raise exception 'FLICKO_NOT_FOUND';
  end if;
  target := coalesce(
    rep.reported_user_id,
    (select v.author_id from public.videos v where v.id = rep.video_id),
    (select c.author_id from public.comments c where c.id = rep.comment_id)
  );

  if p_action = 'dismiss' then
    update public.reports set status = 'dismissed' where id = p_report;
  elsif p_action = 'hide_video' and rep.video_id is not null then
    update public.videos set is_hidden = true where id = rep.video_id;
    update public.reports set status = 'actioned' where video_id = rep.video_id and status = 'open';
  elsif p_action = 'restore_video' and rep.video_id is not null then
    update public.videos set is_hidden = false where id = rep.video_id;
    update public.reports set status = 'dismissed' where video_id = rep.video_id and status = 'open';
  elsif p_action = 'delete_comment' and rep.comment_id is not null then
    delete from public.comments where id = rep.comment_id;
    update public.reports set status = 'actioned' where id = p_report;
  elsif p_action = 'ban_user' and target is not null then
    if exists (select 1 from public.admins a where a.user_id = target) then
      raise exception 'FLICKO_CANNOT_BAN_ADMIN';
    end if;
    update public.profiles set is_banned = true where id = target;
    update public.videos set is_hidden = true where author_id = target;
    update public.reports set status = 'actioned'
     where status = 'open'
       and (reported_user_id = target
            or video_id in (select v.id from public.videos v where v.author_id = target));
  elsif p_action = 'unban_user' and target is not null then
    update public.profiles set is_banned = false where id = target;
  else
    raise exception 'FLICKO_BAD_ACTION';
  end if;
end;
$$;
revoke all on function public.admin_resolve_report(uuid, text) from public, anon;
grant execute on function public.admin_resolve_report(uuid, text) to authenticated;

-- ---------- เพิ่มรูปโปรไฟล์ใน view ที่แสดงอวาตาร์ (ต่อท้ายคอลัมน์เดิม) ----------

create or replace view public.comment_feed with (security_invoker = true) as
select
  c.id, c.video_id, c.author_id, c.parent_id, c.text, c.created_at,
  p.username as author_username,
  p.display_name as author_display_name,
  p.avatar_hue as author_avatar_hue,
  c.base_like_count + (select count(*) from public.comment_likes cl where cl.comment_id = c.id)::int as like_count,
  exists (select 1 from public.comment_likes cl where cl.comment_id = c.id and cl.user_id = (select auth.uid())) as liked_by_me,
  p.avatar_url as author_avatar_url
from public.comments c
join public.profiles p on p.id = c.author_id
where not public.is_blocked_between(c.author_id);

create or replace view public.notification_feed with (security_invoker = true) as
select
  n.id, n.type, n.actor_id, n.video_id, n.comment_id, n.created_at, n.read_at,
  p.username as actor_username,
  p.display_name as actor_display_name,
  p.avatar_hue as actor_avatar_hue,
  v.thumbnail_url as video_thumbnail_url,
  c.text as comment_text,
  exists (select 1 from public.follows f where f.follower_id = (select auth.uid()) and f.followee_id = n.actor_id) as following_actor,
  p.avatar_url as actor_avatar_url
from public.notifications n
join public.profiles p on p.id = n.actor_id
left join public.videos v on v.id = n.video_id
left join public.comments c on c.id = n.comment_id
where n.recipient_id = (select auth.uid())
  and not public.is_blocked_between(n.actor_id);

create or replace view public.conversations with (security_invoker = true) as
select distinct on (t.other_id)
  t.other_id,
  t.body as last_body,
  t.sender_id as last_sender_id,
  t.created_at as last_at,
  p.username as other_username,
  p.display_name as other_display_name,
  p.avatar_hue as other_avatar_hue,
  p.is_demo as other_is_demo,
  (
    select count(*) from public.messages u
    where u.sender_id = t.other_id and u.recipient_id = (select auth.uid()) and u.read_at is null
  )::int as unread_count,
  p.avatar_url as other_avatar_url
from (
  select m.*,
         case when m.sender_id = (select auth.uid()) then m.recipient_id else m.sender_id end as other_id
  from public.messages m
  where m.sender_id = (select auth.uid()) or m.recipient_id = (select auth.uid())
) t
join public.profiles p on p.id = t.other_id
where not public.is_blocked_between(t.other_id)
order by t.other_id, t.created_at desc;
