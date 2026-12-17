-- Flicko demo data: ครีเอเตอร์สมมติ 6 คน, 18 คลิป (ไฟล์คลิปฝังในแอป bundle://), คอมเมนต์ตัวอย่าง
-- รันซ้ำได้ (on conflict do nothing) ลบทิ้งได้ด้วย: delete from public.profiles where is_demo;

with u(k, username, display_name, bio, hue, followers, following, likes, verified) as (values
  ('u_mali','mali.cooks','Mali Srisuk','Street food & 15-minute recipes 🍜 Bangkok',0.04,128400,210,2340000,true),
  ('u_tonkla','tonkla.travels','Tonkla Wong','Backpacking Southeast Asia one bus at a time 🚌',0.55,86200,340,1120000,false),
  ('u_ploy','ploy.moves','Ploy Chaiyo','Dance covers & original choreography 💃',0.9,412000,98,6900000,true),
  ('u_kai','kai.builds','Kai Nakamura','Tiny tech tips. Swift + Kotlin. Coffee.',0.62,23900,155,210000,false),
  ('u_nina','nina.draws','Nina Park','Watercolor in 60 seconds 🎨',0.76,57300,402,880000,false),
  ('u_beam','beam.fit','Beam Rattana','Home workouts, no equipment needed 💪',0.33,198000,61,3100000,true)
)
insert into public.profiles (id, username, display_name, bio, avatar_hue, onboarded, is_verified, is_demo,
                             base_follower_count, base_following_count, base_like_count)
select md5('flicko-' || k)::uuid, username, display_name, bio, hue, true, verified, true, followers, following, likes
from u
on conflict (id) do nothing;

with a(i, k, st, sa, sh) as (values
  (0,'u_mali','original sound','mali.cooks',0.04),
  (1,'u_tonkla','Sunset Drive (Lo-fi Edit)','Flicko Beats',0.08),
  (2,'u_ploy','Neon Steps','Ploy Chaiyo',0.9),
  (3,'u_kai','Rainy Window Loop','Kai Nakamura',0.6),
  (4,'u_nina','Monsoon Bounce (Extended Mix)','Studio Tuk-Tuk',0.45),
  (5,'u_beam','Morning Run 128 BPM','Beam Rattana',0.33)
),
c(n, caption) as (values
  (0,'Pad kra pao in 10 minutes, no fancy tools 🌶️ #thaifood #recipe #quickmeals'),
  (1,'Sunrise at Doi Inthanon was worth the 4am alarm ☁️ #travel #chiangmai #sunrise'),
  (2,'New choreo for this beat, tag a friend who can keep up 👀 @tonkla.travels #dance #challenge'),
  (3,'Stop writing this in SwiftUI, do this instead #swiftui #iosdev #coding'),
  (4,'60-second watercolor sunset 🎨 #art #watercolor #satisfying'),
  (5,'No-equipment leg day you can do in your bedroom #workout #homeworkout #fitness'),
  (6,'ข้าวไข่เจียวกรอบๆ แบบร้านริมทาง #thaifood #streetfood'),
  (7,'Night train Bangkok → Chiang Mai, full tour of the sleeper cabin #travel #train'),
  (8,'Part 2 of the tutorial everyone asked for 🙏 #dance #tutorial'),
  (9,'Kotlin tip: use sealed interfaces for UI state #android #kotlin #coding'),
  (10,'Painting my cat from memory… how did I do? 🐱 #art #cats'),
  (11,'5-minute core burner, save this for later 🔥 #fitness #abs'),
  (12,'Mango sticky rice but make it 3 ingredients 🥭 #dessert #thaifood #recipe'),
  (13,'Hidden waterfall 40 minutes from the city 🌿 #travel #nature #hiddengem'),
  (14,'Freestyle at the night market with @mali.cooks 😂 #dance #friends'),
  (15,'This one keyboard shortcut saves me an hour a day #productivity #coding'),
  (16,'Trying ink + watercolor for the first time #art #satisfying'),
  (17,'Stretch routine for people who sit all day #fitness #stretching #wellness')
)
insert into public.videos (id, author_id, video_url, thumbnail_url, caption, sound_title, sound_artist, sound_hue,
                           base_like_count, base_save_count, share_count, view_count, created_at)
select
  md5('flicko-v' || c.n)::uuid,
  md5('flicko-' || a.k)::uuid,
  'bundle://clip' || (((c.n + c.n / 6) % 6) + 1) || '.mp4',
  'thumb_clip' || (((c.n + c.n / 6) % 6) + 1),
  c.caption, a.st, a.sa, a.sh,
  ((c.n * 7919) % 97 + 3) * 1337,
  ((c.n * 7919) % 97 + 3) * 97,
  ((c.n * 7919) % 97 + 3) * 41,
  ((c.n * 7919) % 97 + 3) * 18211,
  now() - make_interval(mins => (c.n + 1) * 90)
from c join a on a.i = c.n % 6
on conflict (id) do nothing;

-- คอมเมนต์หลัก 4–7 อันต่อคลิป
with t(j, txt) as (
  select ord - 1, txt from unnest(array[
    'This is so satisfying 😍','How long did this take you?','Need the full tutorial!!','สวยมากกก',
    'Saved for later 🔖','The transition at the end 🔥','ชอบเพลงนี้มากเลย','I watched this 10 times already',
    'Underrated creator fr','ทำตามแล้ว อร่อยมาก','Where is this place??','Can you do a part 2?'
  ]) with ordinality as x(txt, ord)
),
authors(j, k) as (values (0,'u_mali'),(1,'u_tonkla'),(2,'u_ploy'),(3,'u_kai'),(4,'u_nina'),(5,'u_beam')),
slots as (
  select v.n, s.m, 4 + v.n % 4 as total
  from generate_series(0, 17) as v(n)
  cross join generate_series(0, 6) as s(m)
  where s.m < 4 + v.n % 4
)
insert into public.comments (id, video_id, author_id, parent_id, text, base_like_count, created_at)
select
  md5('flicko-v' || s.n || '-c' || s.m)::uuid,
  md5('flicko-v' || s.n)::uuid,
  md5('flicko-' || au.k)::uuid,
  null,
  t.txt,
  ((s.n + 2) * (s.total - s.m) * 37) % 2400,
  now() - make_interval(hours => s.m * 3 + s.n % 5 + 1)
from slots s
join t on t.j = (s.n * 3 + s.m) % 12
join authors au on au.j = (s.n + s.m + 1) % 6
on conflict (id) do nothing;

-- เจ้าของคลิปตอบกลับคอมเมนต์ที่ 1 และ 3
with r(j, txt) as (values (0,'Same here 😂'),(1,'Agreed!'),(2,'จริงที่สุด'),(3,'Thank you so much 🙏'))
insert into public.comments (id, video_id, author_id, parent_id, text, base_like_count, created_at)
select
  md5('flicko-v' || v.n || '-c' || m.m || '-r')::uuid,
  vid.id,
  vid.author_id,
  md5('flicko-v' || v.n || '-c' || m.m)::uuid,
  r.txt,
  (v.n * 13 + m.m) % 180,
  now() - make_interval(hours => m.m * 3 + v.n % 5 + 1) + interval '30 minutes'
from generate_series(0, 17) as v(n)
cross join (values (0), (2)) as m(m)
join public.videos vid on vid.id = md5('flicko-v' || v.n)::uuid
join r on r.j = (v.n + m.m) % 4
on conflict (id) do nothing;
