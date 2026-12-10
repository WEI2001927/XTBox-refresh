#!/usr/bin/env bash
# 在任何装了 Xcode 的机器（含云端临时 Mac）上跑：出未签名 ipa
set -euo pipefail
cd "$(dirname "$0")/.."

xcodebuild -project XTBox.xcodeproj -scheme XTBox \
  -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" CODE_SIGN_ENTITLEMENTS="" DEVELOPMENT_TEAM=""

APP=build/Build/Products/Release-iphoneos/XTBox.app
OUT=XTBox-1.0-unsigned-rebuilt.ipa
rm -rf Payload "$OUT"
mkdir -p Payload
cp -R "$APP" Payload/
zip -qr "$OUT" Payload
rm -rf Payload
echo "OK  $(pwd)/$OUT  $(du -h "$OUT" | cut -f1)"
