-- Flicko: เสียงแยกตามคลิปจริง (sound_id) + ปักหมุดคลิปบนโปรไฟล์ (สูงสุด 3)

-- ---------- sound_id ----------
-- เดิมจัดกลุ่มเสียงด้วย ชื่อเพลง + ชื่อคนทำ ทำให้ "original sound" ทุกคลิปของคนเดียวกันรวมเป็นเสียงเดียว
-- ตอนนี้: เสียงต้นฉบับของแต่ละคลิป = id ของคลิปนั้น / ใช้เสียงนี้ หรือ Duet = sound_id ของต้นฉบับ

alter table public.videos add column if not exists sound_id uuid;
alter table public.videos add column if not exists pinned_at timestamptz;
update public.videos set sound_id = id where sound_id is null;
create index if not exists videos_sound_idx on public.videos(sound_id);
create index if not exists videos_author_pinned_idx on public.videos(author_id, pinned_at);

create or replace function public.videos_before_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  source public.videos%rowtype;
begin
  -- ค่าที่ผู้ใช้ไม่ควรตั้งเอง
  new.view_count := 0;
  new.share_count := 0;
  new.base_like_count := 0;
  new.base_save_count := 0;
  new.is_hidden := false;
  new.pinned_at := null;
  new.created_at := now();

  if new.sound_id is not null and new.sound_id <> new.id then
    select * into source
      from public.videos v
     where v.sound_id = new.sound_id
     order by (v.id = new.sound_id) desc, v.created_at
     limit 1;
  end if;

  if source.id is not null then
    -- ใช้เสียงของคลิปอื่น: ชื่อเพลงต้องตรงกับต้นฉบับเสมอ
    new.sound_title := source.sound_title;
    new.sound_artist := source.sound_artist;
    new.sound_hue := source.sound_hue;
  else
    -- เสียงต้นฉบับของคลิปนี้เอง
    new.sound_id := new.id;
    new.sound_title := 'original sound';
    new.sound_artist := coalesce((select p.username from public.profiles p where p.id = new.author_id), new.sound_artist);
  end if;
  return new;
end;
$$;

drop trigger if exists videos_before_insert on public.videos;
create trigger videos_before_insert
  before insert on public.videos
  for each row execute function public.videos_before_insert();

-- ---------- ปักหมุด ----------

create or replace function public.set_pinned(p_video uuid, p_pinned boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'FLICKO_NOT_SIGNED_IN';
  end if;
  if not exists (select 1 from public.videos v where v.id = p_video and v.author_id = auth.uid()) then
    raise exception 'FLICKO_NOT_FOUND';
  end if;
  if p_pinned then
    if (select count(*) from public.videos v
         where v.author_id = auth.uid() and v.pinned_at is not null and v.id <> p_video) >= 3 then
      raise exception 'FLICKO_PIN_LIMIT';
    end if;
    update public.videos set pinned_at = now() where id = p_video and pinned_at is null;
  else
    update public.videos set pinned_at = null where id = p_video;
  end if;
end;
$$;
revoke all on function public.set_pinned(uuid, boolean) from public, anon;
grant execute on function public.set_pinned(uuid, boolean) to authenticated;

-- ---------- video_feed: เพิ่ม sound_id + pinned_at ต่อท้าย ----------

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
  v.base_like_count + (select count(*) from public.likes l where l.video_id = v.id)::integer as like_count,
  v.base_save_count + (select count(*) from public.saves s where s.video_id = v.id)::integer as save_count,
  (select count(*) from public.comments c where c.video_id = v.id)::integer as comment_count,
  exists (select 1 from public.likes l where l.video_id = v.id and l.user_id = (select auth.uid())) as liked_by_me,
  exists (select 1 from public.saves s where s.video_id = v.id and s.user_id = (select auth.uid())) as saved_by_me,
  exists (select 1 from public.follows f where f.followee_id = v.author_id and f.follower_id = (select auth.uid())) as following_author,
  v.sound_id,
  v.pinned_at
from public.videos v
join public.profiles p on p.id = v.author_id
where not v.is_hidden
  and not public.is_blocked_between(v.author_id)
  and not exists (select 1 from public.hidden_videos h where h.video_id = v.id and h.user_id = (select auth.uid()));
