-- ลบข้อมูลตัวอย่างทั้งหมด (ครีเอเตอร์สมมติ 6 คน + คลิป 18 คลิป + คอมเมนต์/ไลก์/แจ้งเตือนที่เกี่ยวข้อง)
-- ใช้ก่อนเปิดให้เพื่อนใช้จริง: Supabase → SQL Editor → วางแล้วกด Run
-- ย้อนกลับได้: รัน migrations/20261217_002_demo_seed.sql ซ้ำ
-- ไม่แตะบัญชีจริงและคลิปที่ผู้ใช้อัปโหลดเอง
begin;
delete from public.profiles where is_demo;
select count(*) as remaining_videos from public.videos;
commit;
