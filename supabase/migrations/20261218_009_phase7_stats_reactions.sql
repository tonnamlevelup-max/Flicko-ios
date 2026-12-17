-- Flicko Phase 7: สถิติครีเอเตอร์ + กดหัวใจ/อีโมจิในแชต

-- ---------- ยอดวิวรายวัน (เก็บต่อคลิปต่อวัน ใช้ทำกราฟสถิติ) ----------

create table if not exists public.video_view_daily (
  video_id uuid not null references public.videos(id) on delete cascade,
  day date not null,
  views integer not null default 0,
  primary key (video_id, day)
);
alter table public.video_view_daily enable row level security;
-- ไม่มี policy: อ่านผ่าน creator_stats เท่านั้น

create or replace function public.record_view(p_video uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  counted boolean := false;
begin
  if uid is null then
    return false;
  end if;
  if not exists (select 1 from public.videos v where v.id = p_video and not v.is_hidden) then
    return false;
  end if;

  insert into public.video_view_log as l (user_id, video_id, last_counted_at)
  values (uid, p_video, now())
  on conflict (user_id, video_id) do update
    set last_counted_at = now()
    where l.last_counted_at < now() - interval '1 hour'
  returning true into counted;

  if coalesce(counted, false) then
    update public.videos set view_count = view_count + 1 where id = p_video;
    insert into public.video_view_daily as d (video_id, day, views)
    values (p_video, (now() at time zone 'Asia/Bangkok')::date, 1)
    on conflict (video_id, day) do update set views = d.views + 1;
    return true;
  end if;
  return false;
end;
$$;

-- สถิติของตัวเอง: ยอดรวม, ยอดวิวและผู้ติดตามใหม่ 14 วันล่าสุด, คลิปยอดนิยม 5 อันดับ
create or replace function public.creator_stats()
returns json
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  today date := (now() at time zone 'Asia/Bangkok')::date;
  result json;
begin
  if uid is null then
    raise exception 'FLICKO_NOT_SIGNED_IN';
  end if;
  select json_build_object(
    'total_views', coalesce((select sum(v.view_count) from public.videos v where v.author_id = uid), 0),
    'total_likes', (select count(*) from public.likes l join public.videos v on v.id = l.video_id where v.author_id = uid),
    'total_comments', (select count(*) from public.comments c join public.videos v on v.id = c.video_id
                       where v.author_id = uid and c.author_id <> uid),
    'followers', (select count(*) from public.follows f where f.followee_id = uid),
    'video_count', (select count(*) from public.videos v where v.author_id = uid),
    'days', (
      select json_agg(json_build_object(
        'day', g.day,
        'views', coalesce((select sum(d.views) from public.video_view_daily d
                            join public.videos v on v.id = d.video_id
                           where v.author_id = uid and d.day = g.day), 0),
        'followers', (select count(*) from public.follows f
                       where f.followee_id = uid
                         and (f.created_at at time zone 'Asia/Bangkok')::date = g.day)
      ) order by g.day)
      from (select generate_series(today - 13, today, interval '1 day')::date as day) g
    ),
    'top', (
      select coalesce(json_agg(t), '[]'::json) from (
        select v.id, v.thumbnail_url, v.caption, v.view_count,
               (select count(*) from public.likes l where l.video_id = v.id) as like_count
          from public.videos v
         where v.author_id = uid and not v.is_hidden
         order by v.view_count desc, v.created_at desc
         limit 5
      ) t
    )
  ) into result;
  return result;
end;
$$;
revoke all on function public.creator_stats() from public, anon;
grant execute on function public.creator_stats() to authenticated;

-- ---------- กดหัวใจ/อีโมจิให้ข้อความในแชต (เฉพาะผู้รับ) ----------

alter table public.messages add column if not exists reaction text;
alter table public.messages drop constraint if exists messages_reaction_check;
alter table public.messages add constraint messages_reaction_check
  check (reaction is null or reaction in ('❤️', '😂', '😮', '😢', '🔥', '👍'));

create or replace function public.react_message(p_message uuid, p_reaction text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'FLICKO_NOT_SIGNED_IN';
  end if;
  update public.messages
     set reaction = p_reaction
   where id = p_message
     and recipient_id = auth.uid();
  if not found then
    raise exception 'FLICKO_NOT_FOUND';
  end if;
end;
$$;
revoke all on function public.react_message(uuid, text) from public, anon;
grant execute on function public.react_message(uuid, text) to authenticated;
