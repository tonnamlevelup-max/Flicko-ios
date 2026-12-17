#!/usr/bin/env python3
"""เช็กข้อความ 2 ภาษา (รันใน CI ก่อน build ทุกครั้ง)

  1. key ใน i18n/strings.tsv และในไฟล์ของแต่ละแพลตฟอร์ม ต้องไม่ซ้ำ
  2. en กับ th ต้องมี key ชุดเดียวกัน
  3. ทุก key ที่โค้ดเรียกใช้ ต้องมีอยู่จริง
  4. จำนวน %@ / %n$s ของ en กับ th ต้องเท่ากัน

ใช้: python3 scripts/check_strings.py [ios|android|all]
"""
import os
import re
import sys
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
errors = []


def err(msg):
    errors.append(msg)


def check_tsv():
    path = os.path.join(ROOT, "i18n", "strings.tsv")
    seen = {}
    with open(path, encoding="utf-8") as f:
        for i, line in enumerate(f, start=1):
            if i == 1 or not line.strip():
                continue
            parts = line.rstrip("\n").split("\t")
            if len(parts) != 3:
                err(f"strings.tsv:{i} needs exactly 3 columns (key, en, th)")
                continue
            key, en, th = parts
            if key in seen:
                err(f"strings.tsv:{i} duplicate key '{key}' (first at line {seen[key]})")
            seen[key] = i
            if en.count("%@") != th.count("%@"):
                err(f"strings.tsv:{i} '{key}' has different %@ count in en/th")


IOS_LINE = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;\s*$')


def read_ios(lang):
    path = os.path.join(ROOT, "ios", "Flicko", "Resources", f"{lang}.lproj", "Localizable.strings")
    result = {}
    with open(path, encoding="utf-8") as f:
        for i, line in enumerate(f, start=1):
            m = IOS_LINE.match(line)
            if not m:
                continue
            key, value = m.group(1), m.group(2)
            if key in result:
                err(f"iOS {lang}: duplicate key '{key}' (line {i})")
            result[key] = value
    return result


def check_ios():
    en, th = read_ios("en"), read_ios("th")
    for k in sorted(set(en) - set(th)):
        err(f"iOS: key '{k}' missing in th")
    for k in sorted(set(th) - set(en)):
        err(f"iOS: key '{k}' missing in en")
    for k in set(en) & set(th):
        if en[k].count("%@") != th[k].count("%@"):
            err(f"iOS: '{k}' placeholder count differs between en and th")
    used = set()
    src = os.path.join(ROOT, "ios", "Flicko")
    pattern = re.compile(r'loc\.(?:t|format)\("([^"]+)"')
    for dirpath, _, files in os.walk(src):
        for name in files:
            if name.endswith(".swift"):
                with open(os.path.join(dirpath, name), encoding="utf-8") as f:
                    used.update(pattern.findall(f.read()))
    for k in sorted(used - set(en)):
        err(f"iOS: code uses key '{k}' but it is not in Localizable.strings")
    print(f"iOS: {len(en)} keys, {len(used)} used in code")


def read_android(lang):
    suffix = "" if lang == "en" else f"-{lang}"
    path = os.path.join(ROOT, "android", "app", "src", "main", "res", f"values{suffix}", "strings.xml")
    result = {}
    for node in ET.parse(path).getroot().findall("string"):
        name = node.get("name")
        if name in result:
            err(f"Android {lang}: duplicate key '{name}'")
        result[name] = node.text or ""
    return result


def check_android():
    en, th = read_android("en"), read_android("th")
    en_translatable = {k for k in en if k != "app_name"}
    for k in sorted(en_translatable - set(th)):
        err(f"Android: key '{k}' missing in values-th")
    for k in sorted(set(th) - set(en)):
        err(f"Android: key '{k}' missing in values (en)")
    placeholder = re.compile(r"%\d+\$s")
    for k in en_translatable & set(th):
        if len(placeholder.findall(en[k])) != len(placeholder.findall(th[k])):
            err(f"Android: '{k}' placeholder count differs between en and th")
    used = set()
    src = os.path.join(ROOT, "android", "app", "src", "main", "java")
    pattern = re.compile(r"R\.string\.([A-Za-z0-9_]+)")
    for dirpath, _, files in os.walk(src):
        for name in files:
            if name.endswith(".kt"):
                with open(os.path.join(dirpath, name), encoding="utf-8") as f:
                    used.update(pattern.findall(f.read()))
    for k in sorted(used - set(en)):
        err(f"Android: code uses R.string.{k} but it is not in strings.xml")
    print(f"Android: {len(en)} keys, {len(used)} used in code")


if __name__ == "__main__":
    target = sys.argv[1] if len(sys.argv) > 1 else "all"
    check_tsv()
    if target in ("ios", "all"):
        check_ios()
    if target in ("android", "all"):
        check_android()
    if errors:
        print("\n".join("✗ " + e for e in errors))
        sys.exit(1)
    print("✓ strings OK")
