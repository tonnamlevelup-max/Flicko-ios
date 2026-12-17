-- โปรเจกต์ Supabase ใหม่ไม่ให้สิทธิ์ตารางกับ role authenticated อัตโนมัติ ต้อง grant เอง
-- (RLS ยังเป็นตัวกำหนดว่าแต่ละคนเห็น/แก้แถวไหนได้)
grant usage on schema public to authenticated;

grant select on public.profiles to authenticated;
grant update (username, display_name, bio, avatar_hue, avatar_url) on public.profiles to authenticated;
grant select on public.user_private to authenticated;
grant select, insert, delete on public.videos to authenticated;
grant update (caption) on public.videos to authenticated;
grant select, insert, delete on public.likes to authenticated;
grant select, insert, delete on public.saves to authenticated;
grant select, insert, delete on public.follows to authenticated;
grant select, insert, delete on public.comments to authenticated;
grant select, insert, delete on public.comment_likes to authenticated;
grant select on public.video_feed, public.profile_stats, public.comment_feed to authenticated;
