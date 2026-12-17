-- Flicko Phase 8: ชื่อเล่น (เห็นคนเดียว) + คลังเพลงของ Flicko + แชตกลุ่ม

-- ---------- ชื่อเล่นที่ตั้งให้คนอื่น (เห็นเฉพาะคนตั้ง) ----------

create table if not exists public.user_nicknames (
  owner_id uuid not null references public.profiles(id) on delete cascade,
  target_id uuid not null references public.profiles(id) on delete cascade,
  nickname text not null check (char_length(btrim(nickname)) between 1 and 30),
  updated_at timestamptz not null default now(),
  primary key (owner_id, target_id)
);
alter table public.user_nicknames enable row level security;
drop policy if exists "nicknames own" on public.user_nicknames;
create policy "nicknames own" on public.user_nicknames
  for select to authenticated using (owner_id = (select auth.uid()));
grant select on public.user_nicknames to authenticated;

-- ว่าง/null = ลบชื่อเล่น
create or replace function public.set_nickname(p_target uuid, p_nickname text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  cleaned text := nullif(btrim(coalesce(p_nickname, '')), '');
begin
  if auth.uid() is null then
    raise exception 'FLICKO_NOT_SIGNED_IN';
  end if;
  if cleaned is null then
    delete from public.user_nicknames where owner_id = auth.uid() and target_id = p_target;
    return;
  end if;
  insert into public.user_nicknames (owner_id, target_id, nickname, updated_at)
  values (auth.uid(), p_target, left(cleaned, 30), now())
  on conflict (owner_id, target_id) do update set nickname = excluded.nickname, updated_at = now();
end;
$$;
revoke all on function public.set_nickname(uuid, text) from public, anon;
grant execute on function public.set_nickname(uuid, text) to authenticated;

-- ---------- คลังเพลง (เพลงแต่งเองของ Flicko ไฟล์อยู่ในแอป) ----------

create table if not exists public.music_tracks (
  id uuid primary key,
  title text not null,
  artist text not null,
  hue double precision not null default 0.6,
  file_name text not null,
  duration_seconds integer not null,
  sort integer not null default 0
);
alter table public.music_tracks enable row level security;
drop policy if exists "music readable" on public.music_tracks;
create policy "music readable" on public.music_tracks for select to authenticated using (true);
grant select on public.music_tracks to authenticated;

insert into public.music_tracks (id, title, artist, hue, file_name, duration_seconds, sort) values
  ('cde3f9c7-b8ee-4ce8-87e6-d1868180f4bc', 'Neon Drift', 'Flicko Studio', 0.78, 'music_neon_drift', 30, 1),
  ('905fa01c-20c5-4360-8d13-20a1b81a5d0b', 'Sunny Steps', 'Flicko Studio', 0.12, 'music_sunny_steps', 30, 2),
  ('a108395f-b743-49a2-980c-2521748557bc', 'Lo-fi Nap', 'Flicko Studio', 0.58, 'music_lofi_nap', 30, 3),
  ('61fd8575-ff9f-4377-801d-41c36de7f180', 'Hype Train', 'Flicko Studio', 0.98, 'music_hype_train', 30, 4),
  ('3224d035-91a7-41c9-947c-6d08543e8c7e', 'Chill Wave', 'Flicko Studio', 0.50, 'music_chill_wave', 30, 5),
  ('451e5844-ecfb-4b38-a893-a89e745387b9', 'Bounce Pop', 'Flicko Studio', 0.88, 'music_bounce_pop', 30, 6)
on conflict (id) do update
  set title = excluded.title, artist = excluded.artist, hue = excluded.hue,
      file_name = excluded.file_name, duration_seconds = excluded.duration_seconds, sort = excluded.sort;

-- โพสต์: sound_id = เพลงในคลัง → ใช้ชื่อเพลงจากคลัง
create or replace function public.videos_before_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  source public.videos%rowtype;
  track public.music_tracks%rowtype;
begin
  new.view_count := 0;
  new.share_count := 0;
  new.base_like_count := 0;
  new.base_save_count := 0;
  new.is_hidden := false;
  new.pinned_at := null;
  new.created_at := now();

  if new.sound_id is not null and new.sound_id <> new.id then
    select * into track from public.music_tracks t where t.id = new.sound_id;
    if track.id is not null then
      new.sound_title := track.title;
      new.sound_artist := track.artist;
      new.sound_hue := track.hue;
      return new;
    end if;
    select * into source
      from public.videos v
     where v.sound_id = new.sound_id
     order by (v.id = new.sound_id) desc, v.created_at
     limit 1;
  end if;

  if source.id is not null then
    new.sound_title := source.sound_title;
    new.sound_artist := source.sound_artist;
    new.sound_hue := source.sound_hue;
  else
    new.sound_id := new.id;
    new.sound_title := 'original sound';
    new.sound_artist := coalesce((select p.username from public.profiles p where p.id = new.author_id), new.sound_artist);
  end if;
  return new;
end;
$$;

-- ---------- แชตกลุ่ม ----------

create table if not exists public.chat_groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 50),
  owner_id uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.chat_group_members (
  group_id uuid not null references public.chat_groups(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  last_read_at timestamptz not null default now(),
  primary key (group_id, user_id)
);
create index if not exists chat_group_members_user_idx on public.chat_group_members(user_id);

create table if not exists public.group_messages (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.chat_groups(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  video_id uuid references public.videos(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists group_messages_group_idx on public.group_messages(group_id, created_at desc);

create or replace function public.is_group_member(p_group uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.chat_group_members m where m.group_id = p_group and m.user_id = auth.uid());
$$;
revoke all on function public.is_group_member(uuid) from public, anon;
grant execute on function public.is_group_member(uuid) to authenticated;

alter table public.chat_groups enable row level security;
alter table public.chat_group_members enable row level security;
alter table public.group_messages enable row level security;

drop policy if exists "groups members read" on public.chat_groups;
create policy "groups members read" on public.chat_groups
  for select to authenticated using (public.is_group_member(id));
drop policy if exists "group members read" on public.chat_group_members;
create policy "group members read" on public.chat_group_members
  for select to authenticated using (public.is_group_member(group_id));
drop policy if exists "group messages read" on public.group_messages;
create policy "group messages read" on public.group_messages
  for select to authenticated using (public.is_group_member(group_id));
drop policy if exists "group messages send" on public.group_messages;
create policy "group messages send" on public.group_messages
  for insert to authenticated
  with check (sender_id = (select auth.uid()) and public.is_group_member(group_id) and public.is_onboarded());

grant select on public.chat_groups, public.chat_group_members, public.group_messages to authenticated;
grant insert (group_id, body, video_id) on public.group_messages to authenticated;
alter table public.group_messages alter column sender_id set default auth.uid();

-- สร้างกลุ่ม: เรา + สมาชิก (สูงสุด 30 คน ข้ามคนที่บล็อกกัน/ถูกแบน)
create or replace function public.create_group(p_name text, p_members uuid[])
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  gid uuid;
  target uuid;
  added integer := 0;
begin
  if me is null or not public.is_onboarded() then
    raise exception 'FLICKO_NOT_ALLOWED';
  end if;
  if coalesce(array_length(p_members, 1), 0) > 30 then
    raise exception 'FLICKO_TOO_MANY';
  end if;
  insert into public.chat_groups (name, owner_id) values (left(btrim(p_name), 50), me) returning id into gid;
  insert into public.chat_group_members (group_id, user_id) values (gid, me);
  foreach target in array coalesce(p_members, '{}'::uuid[]) loop
    continue when target = me;
    continue when public.is_blocked_between(target);
    continue when not exists (select 1 from public.profiles p where p.id = target and p.onboarded and not p.is_banned);
    insert into public.chat_group_members (group_id, user_id) values (gid, target) on conflict do nothing;
    added := added + 1;
  end loop;
  if added = 0 then
    raise exception 'FLICKO_GROUP_EMPTY';
  end if;
  return gid;
end;
$$;
revoke all on function public.create_group(text, uuid[]) from public, anon;
grant execute on function public.create_group(text, uuid[]) to authenticated;

-- เพิ่มคน (สมาชิกคนไหนก็เพิ่มได้ รวมไม่เกิน 31 คน)
create or replace function public.add_group_members(p_group uuid, p_members uuid[])
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  target uuid;
  added integer := 0;
begin
  if not public.is_group_member(p_group) or not public.is_onboarded() then
    raise exception 'FLICKO_NOT_ALLOWED';
  end if;
  foreach target in array coalesce(p_members, '{}'::uuid[]) loop
    exit when (select count(*) from public.chat_group_members m where m.group_id = p_group) >= 31;
    continue when public.is_blocked_between(target);
    continue when not exists (select 1 from public.profiles p where p.id = target and p.onboarded and not p.is_banned);
    insert into public.chat_group_members (group_id, user_id) values (p_group, target) on conflict do nothing;
    if found then
      added := added + 1;
    end if;
  end loop;
  return added;
end;
$$;
revoke all on function public.add_group_members(uuid, uuid[]) from public, anon;
grant execute on function public.add_group_members(uuid, uuid[]) to authenticated;

create or replace function public.leave_group(p_group uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.chat_group_members where group_id = p_group and user_id = auth.uid();
  if not exists (select 1 from public.chat_group_members m where m.group_id = p_group) then
    delete from public.chat_groups where id = p_group;
  end if;
end;
$$;
revoke all on function public.leave_group(uuid) from public, anon;
grant execute on function public.leave_group(uuid) to authenticated;

create or replace function public.mark_group_read(p_group uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.chat_group_members set last_read_at = now()
   where group_id = p_group and user_id = auth.uid();
$$;
revoke all on function public.mark_group_read(uuid) from public, anon;
grant execute on function public.mark_group_read(uuid) to authenticated;

-- รายชื่อสมาชิก (เฉพาะสมาชิกดูได้)
create or replace function public.group_members(p_group uuid)
returns table (id uuid, username text, display_name text, avatar_hue double precision, avatar_url text, is_verified boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_group_member(p_group) then
    raise exception 'FLICKO_NOT_ALLOWED';
  end if;
  return query
  select p.id, p.username, p.display_name, p.avatar_hue, p.avatar_url, p.is_verified
    from public.chat_group_members m
    join public.profiles p on p.id = m.user_id
   where m.group_id = p_group
   order by m.joined_at;
end;
$$;
revoke all on function public.group_members(uuid) from public, anon;
grant execute on function public.group_members(uuid) to authenticated;

-- ข้อความในกลุ่ม + ชื่อคนส่ง
create or replace view public.group_message_feed with (security_invoker = true) as
select
  gm.id, gm.group_id, gm.sender_id, gm.body, gm.video_id, gm.created_at,
  p.username as sender_username,
  p.display_name as sender_display_name,
  p.avatar_hue as sender_avatar_hue,
  p.avatar_url as sender_avatar_url
from public.group_messages gm
join public.profiles p on p.id = gm.sender_id;
grant select on public.group_message_feed to authenticated;

-- รายการกลุ่มของเรา + ข้อความล่าสุด + จำนวนยังไม่อ่าน
create or replace view public.group_conversations with (security_invoker = true) as
select
  g.id as group_id,
  g.name,
  g.owner_id,
  (select count(*) from public.chat_group_members m2 where m2.group_id = g.id)::int as member_count,
  last.body as last_body,
  last.sender_id as last_sender_id,
  lp.username as last_sender_username,
  coalesce(last.created_at, g.created_at) as last_at,
  (select count(*) from public.group_messages u
    where u.group_id = g.id and u.sender_id <> (select auth.uid()) and u.created_at > me.last_read_at)::int as unread_count
from public.chat_groups g
join public.chat_group_members me on me.group_id = g.id and me.user_id = (select auth.uid())
left join lateral (
  select gm.body, gm.sender_id, gm.created_at
    from public.group_messages gm
   where gm.group_id = g.id
   order by gm.created_at desc
   limit 1
) last on true
left join public.profiles lp on lp.id = last.sender_id;
grant select on public.group_conversations to authenticated;

-- ตัวเลขยังไม่อ่าน: รวมข้อความกลุ่มด้วย
create or replace function public.inbox_counts()
returns json
language sql
stable
set search_path = ''
as $$
  select json_build_object(
    'notifications', (select count(*) from public.notifications n where n.recipient_id = auth.uid() and n.read_at is null),
    'messages', (select count(*) from public.messages m where m.recipient_id = auth.uid() and m.read_at is null
                 and not public.is_blocked_between(m.sender_id))
              + (select count(*) from public.group_messages gm
                   join public.chat_group_members me on me.group_id = gm.group_id and me.user_id = auth.uid()
                  where gm.sender_id <> auth.uid() and gm.created_at > me.last_read_at)
  );
$$;

do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'group_messages') then
    alter publication supabase_realtime add table public.group_messages;
  end if;
end $$;

-- ฟังก์ชัน trigger ไม่ต้องให้เรียกผ่าน API
revoke all on function public.videos_before_insert() from public, anon, authenticated;
