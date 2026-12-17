-- Flicko: นับยอดวิว
-- แอปเรียก record_view เมื่อคลิปเล่นอยู่บนจอครบ 2 วินาที
-- กันปั๊มยอด: คนเดียวกันดูคลิปเดิมซ้ำ นับใหม่ได้เมื่อผ่านไป 1 ชั่วโมง

create table if not exists public.video_view_log (
  user_id uuid not null references public.profiles(id) on delete cascade,
  video_id uuid not null references public.videos(id) on delete cascade,
  last_counted_at timestamptz not null default now(),
  primary key (user_id, video_id)
);
create index if not exists video_view_log_video_idx on public.video_view_log(video_id);
alter table public.video_view_log enable row level security;
-- ไม่มี policy: เขียน/อ่านผ่าน record_view เท่านั้น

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
    return true;
  end if;
  return false;
end;
$$;
revoke all on function public.record_view(uuid) from public, anon;
grant execute on function public.record_view(uuid) to authenticated;
