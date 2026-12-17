#!/usr/bin/env python3
"""เขียนค่าเชื่อมต่อ Supabase จาก GitHub Secrets ลงไฟล์ที่ไม่ถูก commit
   - ios/Flicko/Resources/SupabaseConfig.plist
   - android/supabase.properties
ถ้าไม่มี secrets แอปจะเปิดหน้า "เชื่อมต่อเซิร์ฟเวอร์" ให้กรอกเอง (เก็บใน Keychain/Keystore)
"""
import os
import plistlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
url = os.environ.get("SUPABASE_URL", "").strip().rstrip("/")
key = os.environ.get("SUPABASE_PUBLISHABLE_KEY", "").strip()

if not url or not key:
    print("::warning::SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY secrets are not set — the app will ask for them on first launch")
    raise SystemExit(0)

with open(os.path.join(ROOT, "ios", "Flicko", "Resources", "SupabaseConfig.plist"), "wb") as f:
    plistlib.dump({"SUPABASE_URL": url, "SUPABASE_PUBLISHABLE_KEY": key}, f)

with open(os.path.join(ROOT, "android", "supabase.properties"), "w", encoding="utf-8") as f:
    f.write(f"SUPABASE_URL={url}\nSUPABASE_PUBLISHABLE_KEY={key}\n")

print("Supabase config written for iOS and Android")
