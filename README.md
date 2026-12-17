# Flicko

แอปวิดีโอสั้นแนวตั้ง (iOS + Android) แบรนด์ของเราเอง ชื่อ โลโก้ สี และไอคอน ออกแบบใหม่ทั้งหมด

| | iOS | Android |
|---|---|---|
| ภาษา / UI | Swift 5 + SwiftUI | Kotlin + Jetpack Compose |
| โปรเจกต์ | XcodeGen (`ios/project.yml`) | Gradle (`android/`) |
| ขั้นต่ำ | iOS 17 | Android 8.0 (API 26) |
| Build | GitHub Actions `macos-15` / Xcode 16.4 | GitHub Actions `ubuntu-latest` |
| ไฟล์ที่ได้ | `.ipa` แบบ unsigned → Sideloadly | `.apk` (debug) ติดตั้งได้ทันที |
| เวอร์ชันปัจจุบัน | **0.5.0 (5)** | **0.5.0 (5)** |

---

## โครงสร้าง

```
Flicko/
├─ .github/workflows/
│  ├─ build-ipa.yml      # iOS → IPA (unsigned)
│  ├─ build-apk.yml      # Android → APK
│  └─ preview.yml        # Simulator/APK → Appetize (ใช้ secret APPETIZE_TOKEN)
├─ i18n/strings.tsv      # ข้อความ 2 ภาษา (แหล่งเดียว แก้ที่นี่ที่เดียว)
├─ scripts/
│  ├─ gen_strings.py     # สร้างไฟล์ข้อความของ iOS + Android จาก strings.tsv
│  ├─ check_strings.py   # เช็ก key ซ้ำ / en-th ไม่ครบ / key ที่โค้ดใช้แต่ไม่มี (CI รันทุกครั้ง)
│  └─ appetize_upload.sh
├─ ios/
│  ├─ project.yml        # ← เลขเวอร์ชันอยู่ที่นี่
│  └─ Flicko/ App, Core, Models, Stores, Feed, Comments, Profile, Discover, Inbox, Create, Resources
└─ android/
   ├─ app/build.gradle.kts  # ← versionName / versionCode
   └─ app/src/main/java/com/flicko/app/ feed, comments, profile, discover, inbox, create, data, ui
```

## วิธี build (ไม่ต้องมี Mac)

1. สร้าง repo บน GitHub แล้วอัปโหลดทุกไฟล์ในโฟลเดอร์นี้ (รวม `.github`)
2. แท็บ **Actions** → เลือก workflow → **Run workflow**
   - **Build IPA (unsigned)** → ดาวน์โหลด artifact `Flicko-ipa-…` → แตก zip ได้ `.ipa` → ลงเครื่องด้วย Sideloadly + Apple ID ฟรี (หมดอายุทุก 7 วัน)
   - **Build APK** → ดาวน์โหลด `Flicko-apk-…` → ติดตั้งบนมือถือ Android ได้เลย
   - **Preview on Appetize** → เลือก `ios` หรือ `android` → ลิงก์จะขึ้นในหน้าสรุปของงาน (Summary)
3. ตั้งค่า Appetize ครั้งแรก: Settings → Secrets and variables → Actions
   - **Secrets** → `APPETIZE_TOKEN` = API token จาก appetize.io
   - (ไม่บังคับ) **Variables** → `APPETIZE_IOS_KEY` / `APPETIZE_ANDROID_KEY` = public key ที่ได้จากการอัปโหลดครั้งแรก เพื่อให้ครั้งต่อไปอัปเดตลิงก์เดิม

> push เข้า `main` ที่แก้ไฟล์ใน `ios/` หรือ `android/` จะ build ให้อัตโนมัติด้วย

## แก้ข้อความ / เพิ่มภาษา

1. แก้ `i18n/strings.tsv` (คอลัมน์ `key`, `en`, `th` คั่นด้วย Tab) ตัวแปรใช้ `%@`
2. รัน `python3 scripts/gen_strings.py` (บน Windows ติดตั้ง Python แล้วรันใน PowerShell ได้)
3. รัน `python3 scripts/check_strings.py` ต้องขึ้น `✓ strings OK`

ภาษาเริ่มต้นของแอปคืออังกฤษ เปลี่ยนเป็นไทยได้ที่ โปรไฟล์ → การตั้งค่า → ภาษา

---

## แผนงาน

| เฟส | เนื้อหา | สถานะ |
|---|---|---|
| 1 | หน้า For You (ปัด/เล่นอัตโนมัติ/วนซ้ำ/preload/แตะหยุด/แตะสองครั้งหัวใจ), Following/For You, ปุ่มด้านขวาครบ, แคปชัน+เพลงเลื่อนวิ่ง, คอมเมนต์ (ในเครื่อง), แถบล่าง, โปรไฟล์+แก้ไข, ค้นหาในข้อมูลตัวอย่าง, 2 ภาษา | ✅ ส่งแล้ว |
| **2** | Supabase: สมัคร/ล็อกอิน (อีเมล + Google), ยืนยันอายุ 13+, โปรไฟล์ ฟีด ไลก์ ติดตาม บันทึก คอมเมนต์ จากเซิร์ฟเวอร์ | ✅ ส่งแล้ว |
| **3** | อัดคลิป (หลายช่วง/จับเวลา), เลือกจากคลัง, ตัดช่วง, แคปชัน, บีบไฟล์ + อัปโหลด, รายงาน/บล็อก/ซ่อน/ลบคลิป | ✅ ส่งแล้ว |
| **4** | Inbox: แจ้งเตือนในแอป (ไลก์/คอมเมนต์/ติดตาม) + ข้อความส่วนตัว แบบ Realtime, ตัวเลขยังไม่อ่านบนแท็บ | ✅ ส่งแล้ว |
| **5** | แคชวิดีโอ, แจ้งเตือนตอนปิดแอป (ไม่ใช้ Firebase), หน้าแฮชแท็ก/เพลง, หน้า Release + คู่มือติดตั้งให้เพื่อน | ✅ ส่งแล้ว |

## Backend: Supabase แพ็กเกจฟรี (ตรวจสอบ ธ.ค. 2026)

| รายการ | ฟรี |
|---|---|
| ฐานข้อมูล | 500 MB |
| พื้นที่ไฟล์ (วิดีโอ+รูป) | **1 GB** |
| ขนาดไฟล์ต่อครั้ง | **50 MB** |
| Egress (ข้อมูลที่โหลดออก) | 5 GB + 5 GB (cached) ต่อเดือน |
| ผู้ใช้ที่ใช้งานต่อเดือน | 50,000 |
| ข้อจำกัดอื่น | ไม่มีใครใช้ 1 สัปดาห์ → โปรเจกต์ถูกพัก (กด restore ได้), มีได้ 2 โปรเจกต์ |

**พูดตรงๆ:** ข้อมูลผู้ใช้/ไลก์/คอมเมนต์ใช้แพ็กเกจฟรีได้สบาย แต่ **วิดีโอคือคอขวด** คลิป 30 วินาทีที่บีบแล้วประมาณ 3–6 MB → เก็บได้ราว 200–300 คลิป และดูได้ราว 1,500–3,000 ครั้ง/เดือน ก่อนชนเพดาน egress เหมาะสำหรับทดสอบกับเพื่อนกลุ่มเล็ก ถ้าจะเปิดให้คนทั่วไปใช้ ค่อยย้ายที่เก็บวิดีโอไปบริการที่ค่าโหลดออกถูก (ออกแบบโค้ดเฟส 2 ให้สลับที่เก็บวิดีโอได้)

**ข้อจำกัดจาก Apple ID ฟรี:** ไม่มี Push Notification → แจ้งเตือนจะเป็นแบบในแอป (Supabase Realtime) ตอนเปิดแอปอยู่ · Sign in with Apple ใช้ไม่ได้ → ใช้อีเมล + Google

### สิ่งที่ต้องเตรียมก่อนเริ่มเฟส 2

1. สมัคร supabase.com (ใช้ GitHub ล็อกอินได้) → **New project** → ตั้งชื่อ `flicko`, ตั้งรหัสผ่านฐานข้อมูล (จดไว้), Region เลือก **Southeast Asia (Singapore)**
2. Project Settings → **API** → จด `Project URL` และ `anon public key` (แอปจะให้กรอกในหน้าตั้งค่าแล้วเก็บใน Keychain/Keystore ไม่ฝังในโค้ดหรือ repo)
3. Authentication → Providers → เปิด **Email** (เฟส 2 จะส่งไฟล์ SQL สร้างตาราง + Row Level Security + bucket ให้ คุณแค่วางใน SQL Editor แล้วกด Run)
4. ถ้าจะใช้ Google: สร้าง OAuth Client ใน Google Cloud Console (iOS + Android + Web) — จะเขียนขั้นตอนทีละคลิกให้ตอนเฟส 2

---

## ฐานข้อมูล (Supabase)

ไฟล์ SQL อยู่ใน `supabase/migrations/` (รันตามลำดับเลข) — โปรเจกต์ Flicko ถูกตั้งค่าครบแล้ว
- ตาราง: profiles, user_private (วันเกิด อ่านได้แค่เจ้าของ), videos, likes, saves, follows, comments, comment_likes
- View: video_feed, profile_stats, comment_feed (นับยอด + liked_by_me ฯลฯ)
- ทุกตารางเปิด RLS: แก้ได้เฉพาะของตัวเอง และต้องผ่านการยืนยันอายุ (onboarded) ก่อนถึงจะกดไลก์/ติดตาม/คอมเมนต์ได้
- อายุต่ำกว่า 13 ปี: ฐานข้อมูลปฏิเสธตั้งแต่ตอนสมัคร (trigger) และตอน onboarding (RPC)
- Inbox (เฟส 4): notifications สร้างอัตโนมัติด้วย trigger (ไม่แจ้งตัวเอง/คนที่บล็อกกัน), messages ส่งได้เฉพาะคนที่ยืนยันอายุแล้วและไม่ได้บล็อกกัน, RPC `inbox_counts` / `mark_notifications_read` / `mark_thread_read`, เปิด Realtime ให้ 2 ตารางนี้
- ข้อมูลตัวอย่าง: ครีเอเตอร์สมมติ 6 คน (`is_demo = true`) ลบทั้งหมดได้ด้วย `delete from public.profiles where is_demo;`

## แจกให้เพื่อนทดสอบ

- Actions → **Release (for friends)** → Run workflow → ได้หน้า Releases ที่มี .apk และ .ipa ให้โหลดโดยไม่ต้องมีบัญชี GitHub
- ส่งลิงก์ https://github.com/tonnamlevelup-max/Flicko-ios/releases พร้อมคู่มือ `docs/INSTALL-friends.md`
- อีเมลยืนยันตอนสมัคร: ดู `docs/SMTP-setup.md`
- ลบข้อมูลตัวอย่างก่อนใช้จริง: `supabase/scripts/remove_demo_data.sql`

## บันทึกการเปลี่ยนแปลง

### 0.5.0 (5) — เฟส 5
- แคชวิดีโอบนเครื่อง 300 MB: คลิปถัดไปโหลดเก็บล่วงหน้า ดูซ้ำไม่ดึงจากเซิร์ฟเวอร์อีก (ลื่นขึ้น + ประหยัดโควตา egress) ล้างได้ในหน้าตั้งค่า
- แจ้งเตือนตอนปิดแอปแบบไม่ใช้ Firebase/Apple Push: Android เช็กทุก ~15 นาที (WorkManager), iOS ให้ระบบปลุกมาเช็ก (ไม่แน่นอน) ปิดได้ในหน้าตั้งค่า
- แตะ #แฮชแท็กในแคปชัน หรือชื่อเพลง/แผ่นเสียงหมุน → หน้ารวมคลิปของแท็ก/เพลงนั้น (หน้าค้นหาก็กดแท็กเข้าหน้านี้)
- iOS: แก้การเข้ารหัส query (ค่าที่มี & = + เช่นชื่อเพลง "A & B" จะไม่พังแล้ว)
- Android: ใช้กุญแจเซ็นตัวเดิมทุก build → อัปเดตทับได้ไม่ต้องลบแอป (หลังจากลงตัวนี้ครั้งแรก)
- Android: API client ตัวเดียวทั้งแอป กันการต่ออายุ token ซ้อนกันจนหลุดล็อกอิน
- เพิ่ม workflow `release.yml`, คู่มือ `docs/INSTALL-friends.md`, `docs/SMTP-setup.md`, สคริปต์ลบข้อมูลตัวอย่าง

### 0.4.0 (4) — เฟส 4
- แท็บ Inbox: ส่วน "กิจกรรม" (ไลก์ คอมเมนต์ ตอบกลับ ผู้ติดตามใหม่ + ปุ่มติดตามกลับ, แตะเพื่อเปิดคลิป) และ "ข้อความ"
- แชตส่วนตัว: ฟองข้อความ, ส่งแล้วขึ้นทันที, เริ่มแชตใหม่จากปุ่ม ✎ หรือปุ่ม "ข้อความ" ในโปรไฟล์
- Realtime (WebSocket) ข้อความ/แจ้งเตือนเด้งทันทีขณะเปิดแอป + เช็กซ้ำทุก 30 วิ, ตัวเลขยังไม่อ่านบนแท็บ Inbox
- ความปลอดภัย: บล็อกแล้วส่งข้อความหากันไม่ได้และไม่มีแจ้งเตือนข้ามกัน
- Android เพิ่ม OkHttp 4.12.0 (สำหรับ WebSocket)
- ข้อจำกัด: ยังไม่มี push ตอนปิดแอป (iOS ใช้ Apple ID ฟรีทำ push ไม่ได้)

### 0.3.0 (3) — เฟส 3
- ปุ่ม + เปิดกล้อง: แตะ = เริ่ม/หยุด, กดค้าง = อัดระหว่างกด, อัดได้หลายช่วง (ลบช่วงล่าสุดได้), จับเวลา 3/10 วิ, สูงสุด 60 วิ
- สลับกล้องได้ก่อนเริ่มอัด (หลังเริ่มอัดแล้วต้องลบทุกช่วงก่อน เพื่อให้ไฟล์ต่อกันได้)
- เลือกคลิปจากคลังรูป → ตัดช่วง (1–60 วิ) → แคปชัน → โพสต์
- บีบไฟล์เป็น mp4 ความสูง 960 px ก่อนอัปโหลด (ไม่เกิน 45 MB) + สร้างรูปปกอัตโนมัติ
- ไฟล์เก็บใน Supabase Storage bucket `videos` (อัปโหลดได้เฉพาะโฟลเดอร์ของตัวเอง)
- ปุ่ม ··· บนคลิป: รายงาน, ไม่สนใจ (ซ่อน), บล็อก, ลบคลิป (ของเรา)
- โปรไฟล์คนอื่น: รายงานบัญชี / บล็อก / เลิกบล็อก
- คลิปที่ถูกรายงานจากผู้ใช้ต่างกัน 5 คนจะถูกซ่อนอัตโนมัติรอตรวจ (ดูรายงานได้ในตาราง `reports`)
- ปุ่ม Google แจ้งในแอปเมื่อเซิร์ฟเวอร์ยังไม่เปิด Google (ไม่ขึ้นหน้า error ดิบแล้ว)

### 0.2.0 (2) — เฟส 2
- ล็อกอินด้วยอีเมล และ Google (OAuth + PKCE ผ่านหน้าล็อกอินของระบบ ไม่ใช้ SDK)
- ยืนยันอายุ 13+ ตอนสมัคร / ตอนล็อกอิน Google ครั้งแรก
- ฟีด โปรไฟล์ ไลก์ บันทึก ติดตาม คอมเมนต์ ค้นหา ดึงจาก Supabase จริง
- token และค่าเซิร์ฟเวอร์เก็บใน Keychain (iOS) / Keystore (Android) ไม่อยู่ใน repo
- CI เขียนค่า Supabase จาก GitHub Secrets ตอน build

### 0.1.0 (1) — เฟส 1
- โปรเจกต์ใหม่ทั้งหมด (iOS + Android + workflows 3 ไฟล์)
- คลิปตัวอย่าง 6 คลิปฝังในแอป (สร้างขึ้นเอง ไม่มีลิขสิทธิ์คนอื่น) + ครีเอเตอร์สมมติ 6 คน 18 โพสต์
