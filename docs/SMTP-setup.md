# อีเมลยืนยันตอนสมัคร (ไม่บังคับ)

## ตัวเลือกที่ง่ายที่สุด: ปิดการยืนยันอีเมล (แนะนำสำหรับกลุ่มเพื่อน)

Supabase → Authentication → Sign In / Providers → Email → ปิด **Confirm email** → Save
สมัครแล้วเข้าใช้ได้ทันที ข้อเสีย: ใครใส่อีเมลมั่วก็สมัครได้ (แต่ยังต้องผ่านการยืนยันอายุ 13+)

ทำไมไม่ใช้อีเมลของ Supabase เอง: ระบบอีเมลในตัว **ส่งได้แค่อีเมลของทีมในโปรเจกต์** และจำกัด 2 ฉบับต่อชั่วโมง
เพื่อนที่สมัครจะไม่ได้รับอีเมลเลย

## ถ้าอยากเปิดการยืนยันอีเมล: ใช้ Brevo (ฟรี 300 ฉบับ/วัน ไม่ต้องมีโดเมน)

1. สมัคร brevo.com (ฟรี)
2. Senders, Domains & Dedicated IPs → Senders → เพิ่มอีเมลผู้ส่ง (เช่น Gmail ของคุณ) แล้วกดยืนยันในอีเมล
3. SMTP & API → แท็บ SMTP → กด Generate a new SMTP key
   **คัดลอก key นี้ไปวางใน Supabase เท่านั้น อย่าส่งในแชตหรือใส่ในโค้ด**
4. Supabase → Authentication → Emails → SMTP Settings → เปิด Enable custom SMTP แล้วกรอก:
   - Sender email: อีเมลที่ยืนยันในข้อ 2
   - Sender name: Flicko
   - Host: `smtp-relay.brevo.com`
   - Port: `587`
   - Username: Login ที่แสดงในหน้า SMTP ของ Brevo
   - Password: SMTP key จากข้อ 3
5. Save → เปิด **Confirm email** กลับมา
6. ตรวจว่า Authentication → URL Configuration → Redirect URLs ยังมี `flicko://auth-callback`

หมายเหตุ: อีเมลที่ส่ง "ในนาม Gmail" ผ่านบริการอื่นอาจเข้าถังขยะ ถ้าจะจริงจังควรมีโดเมนของตัวเอง
(เช่นใช้ Resend: ฟรี 3,000 ฉบับ/เดือน สูงสุด 100/วัน แต่ต้องยืนยันโดเมน)
หลังเปิด custom SMTP ไปที่ Authentication → Rate Limits เพื่อปรับจำนวนอีเมลต่อชั่วโมงได้
