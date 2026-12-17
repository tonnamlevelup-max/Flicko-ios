-- แก้โปรไฟล์ของตัวเองผ่าน RPC (Android ใช้ เพราะ HttpURLConnection ไม่รองรับ PATCH)
create or replace function public.update_my_profile(p_display_name text, p_username text, p_bio text, p_avatar_hue double precision)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  uname text := lower(trim(p_username));
begin
  if auth.uid() is null then
    raise exception 'FLICKO_NOT_SIGNED_IN';
  end if;
  if uname !~ '^[a-z0-9._]{2,24}$' then
    raise exception 'FLICKO_USERNAME_INVALID';
  end if;
  if exists (select 1 from public.profiles p where p.username = uname and p.id <> auth.uid()) then
    raise exception 'FLICKO_USERNAME_TAKEN';
  end if;
  update public.profiles
     set display_name = left(trim(coalesce(p_display_name, '')), 40),
         username = uname,
         bio = left(coalesce(p_bio, ''), 80),
         avatar_hue = coalesce(p_avatar_hue, avatar_hue)
   where id = auth.uid();
end;
$$;

revoke all on function public.update_my_profile(text, text, text, double precision) from public, anon;
grant execute on function public.update_my_profile(text, text, text, double precision) to authenticated;
