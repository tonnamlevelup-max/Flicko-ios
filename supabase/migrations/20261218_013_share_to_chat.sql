-- Flicko: แชร์คลิปให้เพื่อนในแชต
alter table public.messages add column if not exists video_id uuid references public.videos(id) on delete set null;

-- ส่งคลิปให้หลายคนพร้อมกัน (สูงสุด 20 คน) ข้อความแนบไม่บังคับ
-- ข้ามคนที่บล็อกกัน / ตัวเอง และนับยอดแชร์ +1 ต่อครั้ง
create or replace function public.share_video(p_video uuid, p_recipients uuid[], p_note text default null)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  author uuid;
  note text := nullif(btrim(coalesce(p_note, '')), '');
  target uuid;
  sent integer := 0;
begin
  if me is null then
    raise exception 'FLICKO_NOT_SIGNED_IN';
  end if;
  if not public.is_onboarded() then
    raise exception 'FLICKO_NOT_ALLOWED';
  end if;
  select v.author_id into author from public.videos v where v.id = p_video and not v.is_hidden;
  if author is null or public.is_blocked_between(author) then
    raise exception 'FLICKO_NOT_FOUND';
  end if;
  if coalesce(array_length(p_recipients, 1), 0) > 20 then
    raise exception 'FLICKO_TOO_MANY';
  end if;

  foreach target in array coalesce(p_recipients, '{}'::uuid[]) loop
    continue when target = me;
    continue when public.is_blocked_between(target);
    continue when not exists (select 1 from public.profiles p where p.id = target and not p.is_banned);
    insert into public.messages (sender_id, recipient_id, body, video_id)
    values (me, target, left(coalesce(note, '🎬'), 1000), p_video);
    sent := sent + 1;
  end loop;

  if sent > 0 then
    update public.videos set share_count = share_count + 1 where id = p_video;
  end if;
  return sent;
end;
$$;
revoke all on function public.share_video(uuid, uuid[], text) from public, anon;
grant execute on function public.share_video(uuid, uuid[], text) to authenticated;
