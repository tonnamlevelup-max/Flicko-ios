#!/usr/bin/env bash
# อัปโหลดแอปขึ้น Appetize.io
#   ใช้: APPETIZE_TOKEN=... [APP_KEY=...] bash scripts/appetize_upload.sh <ios|android> <file>
#   APP_KEY ว่าง = สร้างแอปใหม่, มีค่า = อัปเดตแอปเดิม (ลิงก์เดิม)
set -euo pipefail

PLATFORM="$1"
FILE="$2"

if [ -z "${APPETIZE_TOKEN:-}" ]; then
  echo "::error::Missing secret APPETIZE_TOKEN (Settings → Secrets and variables → Actions)"
  exit 1
fi

if [ -n "${APP_KEY:-}" ]; then
  URL="https://api.appetize.io/v1/apps/${APP_KEY}"
  echo "Updating existing Appetize app ${APP_KEY}"
else
  URL="https://api.appetize.io/v1/apps"
  echo "Creating a new Appetize app"
fi

RESPONSE=$(curl --fail-with-body -sS -X POST "$URL" \
  -H "X-API-KEY: ${APPETIZE_TOKEN}" \
  -F "file=@${FILE}" \
  --form-string "platform=${PLATFORM}" \
  --form-string "note=Flicko ${GITHUB_SHA:-local}")

PUBLIC_KEY=$(echo "$RESPONSE" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("publicKey",""))')
if [ -z "$PUBLIC_KEY" ]; then
  echo "::error::Upload failed: $RESPONSE"
  exit 1
fi

LINK="https://appetize.io/app/${PUBLIC_KEY}"
echo "Appetize link: ${LINK}"
{
  echo "### Appetize preview (${PLATFORM})"
  echo ""
  echo "[เปิดแอปในเบราว์เซอร์](${LINK})"
  echo ""
  echo "Public key: \`${PUBLIC_KEY}\` — ใส่ไว้ใน Variables ชื่อ APPETIZE_$(echo "$PLATFORM" | tr '[:lower:]' '[:upper:]')_KEY เพื่อให้ครั้งต่อไปใช้ลิงก์เดิม"
} >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
