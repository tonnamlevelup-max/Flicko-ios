-- Flicko Phase 4: แจ้งเตือนในแอป + ข้อความส่วนตัว + Realtime

-- ---------- Notifications ----------

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  actor_id uuid not null references public.profiles(id) on delete cascade,
  type text not null check (type in ('like', 'comment', 'reply', 'follow')),
  video_id uuid references public.videos(id) on delete cascade,
  comment_id uuid references public.comments(id) on delete cascade,
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists notifications_recipient_idx on public.notifications(recipient_id, created_at desc);
create index if not exists notifications_unread_idx on public.notifications(recipient_id) where read_at is null;

alter table public.notifications enable row level security;
grant select, delete on public.notifications to authenticated;

drop policy if exists "notifications read own" on public.notifications;
create policy "notifications read own" on public.notifications
  for select to authenticated using (recipient_id = (select auth.uid()));
drop policy if exists "notifications delete own" on public.notifications;
create policy "notifications delete own" on public.notifications
  for delete to authenticated using (recipient_id = (select auth.uid()));

-- สร้างแจ้งเตือน (ไม่แจ้งตัวเอง, ไม่แจ้งถ้าบล็อกกัน, ไม่แจ้งบัญชีตัวอย่าง)
create or replace function public.notify(p_recipient uuid, p_actor uuid, p_type text, p_video uuid, p_comment uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_recipient is null or p_actor is null or p_recipient = p_actor then
    return;
  end if;
  if exists (select 1 from public.profiles p where p.id = p_recipient and p.is_demo) then
    return;
  end if;
  if exists (
    select 1 from public.blocks b
    where (b.blocker_id = p_recipient and b.blocked_id = p_actor)
       or (b.blocker_id = p_actor and b.blocked_id = p_recipient)
  ) then
    return;
  end if;
  insert into public.notifications (recipient_id, actor_id, type, video_id, comment_id)
  values (p_recipient, p_actor, p_type, p_video, p_comment);
end;
$$;
revoke all on function public.notify(uuid, uuid, text, uuid, uuid) from public, anon, authenticated;

create or replace function public.on_like_notify()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  perform public.notify((select v.author_id from public.videos v where v.id = new.video_id), new.user_id, 'like', new.video_id, null);
  return new;
end;
$$;

create or replace function public.on_comment_notify()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  video_author uuid := (select v.author_id from public.videos v where v.id = new.video_id);
  parent_author uuid := (select c.author_id from public.comments c where c.id = new.parent_id);
begin
  if parent_author is not null then
    perform public.notify(parent_author, new.author_id, 'reply', new.video_id, new.id);
  end if;
  if video_author is distinct from parent_author then
    perform public.notify(video_author, new.author_id, 'comment', new.video_id, new.id);
  end if;
  return new;
end;
$$;

create or replace function public.on_follow_notify()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  perform public.notify(new.followee_id, new.follower_id, 'follow', null, null);
  return new;
end;
$$;

revoke all on function public.on_like_notify() from public, anon, authenticated;
revoke all on function public.on_comment_notify() from public, anon, authenticated;
revoke all on function public.on_follow_notify() from public, anon, authenticated;

drop trigger if exists likes_notify on public.likes;
create trigger likes_notify after insert on public.likes for each row execute function public.on_like_notify();
drop trigger if exists comments_notify on public.comments;
create trigger comments_notify after insert on public.comments for each row execute function public.on_comment_notify();
drop trigger if exists follows_notify on public.follows;
create trigger follows_notify after insert on public.follows for each row execute function public.on_follow_notify();

create or replace view public.notification_feed with (security_invoker = true) as
select
  n.id, n.type, n.actor_id, n.video_id, n.comment_id, n.created_at, n.read_at,
  p.username as actor_username,
  p.display_name as actor_display_name,
  p.avatar_hue as actor_avatar_hue,
  v.thumbnail_url as video_thumbnail_url,
  c.text as comment_text,
  exists (select 1 from public.follows f where f.follower_id = (select auth.uid()) and f.followee_id = n.actor_id) as following_actor
from public.notifications n
join public.profiles p on p.id = n.actor_id
left join public.videos v on v.id = n.video_id
left join public.comments c on c.id = n.comment_id
where n.recipient_id = (select auth.uid())
  and not public.is_blocked_between(n.actor_id);

grant select on public.notification_feed to authenticated;

create or replace function public.mark_notifications_read()
returns void language sql security invoker set search_path = ''
as $$
  update public.notifications set read_at = now()
  where recipient_id = auth.uid() and read_at is null;
$$;
grant update (read_at) on public.notifications to authenticated;
drop policy if exists "notifications update own" on public.notifications;
create policy "notifications update own" on public.notifications
  for update to authenticated using (recipient_id = (select auth.uid())) with check (recipient_id = (select auth.uid()));
revoke all on function public.mark_notifications_read() from public, anon;
grant execute on function public.mark_notifications_read() to authenticated;

-- ---------- Direct messages ----------

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(trim(body)) between 1 and 1000),
  created_at timestamptz not null default now(),
  read_at timestamptz,
  check (sender_id <> recipient_id)
);
create index if not exists messages_pair_idx on public.messages(sender_id, recipient_id, created_at desc);
create index if not exists messages_recipient_idx on public.messages(recipient_id, created_at desc);
create index if not exists messages_unread_idx on public.messages(recipient_id) where read_at is null;

alter table public.messages enable row level security;
grant select, insert on public.messages to authenticated;
grant update (read_at) on public.messages to authenticated;

drop policy if exists "messages read own" on public.messages;
create policy "messages read own" on public.messages
  for select to authenticated
  using (sender_id = (select auth.uid()) or recipient_id = (select auth.uid()));

drop policy if exists "messages send" on public.messages;
create policy "messages send" on public.messages
  for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and public.is_onboarded()
    and not public.is_blocked_between(recipient_id)
  );

drop policy if exists "messages mark read" on public.messages;
create policy "messages mark read" on public.messages
  for update to authenticated
  using (recipient_id = (select auth.uid()))
  with check (recipient_id = (select auth.uid()));

create or replace function public.mark_thread_read(p_other uuid)
returns void language sql security invoker set search_path = ''
as $$
  update public.messages set read_at = now()
  where recipient_id = auth.uid() and sender_id = p_other and read_at is null;
$$;
revoke all on function public.mark_thread_read(uuid) from public, anon;
grant execute on function public.mark_thread_read(uuid) to authenticated;

-- รายการแชต: ข้อความล่าสุดของแต่ละคน + จำนวนที่ยังไม่อ่าน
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
  )::int as unread_count
from (
  select m.*,
         case when m.sender_id = (select auth.uid()) then m.recipient_id else m.sender_id end as other_id
  from public.messages m
  where m.sender_id = (select auth.uid()) or m.recipient_id = (select auth.uid())
) t
join public.profiles p on p.id = t.other_id
where not public.is_blocked_between(t.other_id)
order by t.other_id, t.created_at desc;

grant select on public.conversations to authenticated;

-- ตัวเลขจุดแดงบนแถบล่าง
create or replace function public.inbox_counts()
returns json language sql stable security invoker set search_path = ''
as $$
  select json_build_object(
    'notifications', (select count(*) from public.notifications n where n.recipient_id = auth.uid() and n.read_at is null),
    'messages', (select count(*) from public.messages m where m.recipient_id = auth.uid() and m.read_at is null
                 and not public.is_blocked_between(m.sender_id))
  );
$$;
revoke all on function public.inbox_counts() from public, anon;
grant execute on function public.inbox_counts() to authenticated;

-- ---------- Realtime ----------

do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'messages') then
    alter publication supabase_realtime add table public.messages;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'notifications') then
    alter publication supabase_realtime add table public.notifications;
  end if;
end $$;
