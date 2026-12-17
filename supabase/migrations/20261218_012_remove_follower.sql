-- Flicko: เอาผู้ติดตามออก (จากรายชื่อผู้ติดตามของตัวเอง)
create or replace function public.remove_follower(p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'FLICKO_NOT_SIGNED_IN';
  end if;
  delete from public.follows
   where follower_id = p_user
     and followee_id = auth.uid();
end;
$$;
revoke all on function public.remove_follower(uuid) from public, anon;
grant execute on function public.remove_follower(uuid) to authenticated;
