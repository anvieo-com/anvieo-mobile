#!/usr/bin/env bash
# Build & arsip iOS untuk edisi whitelabel Kopel (Presensi KBM).
#
# Branding di dalam aplikasi (login NIK, logo, tenant_schema) berasal dari
# APP_EDITION di .env.kopel.json. Sisi native (bundle id, nama, ikon) di-override
# di sini lewat build setting xcodebuild, jadi proyek Xcode TIDAK perlu diubah
# dan edisi umum tetap seperti semula.
#
# Prasyarat:
#   - App ID "id.co.kbmsolutions.presensi.rendyv2" sudah terdaftar di akun Apple
#     Developer, beserta profil provisioning-nya.
#   - Set APPLE_TEAM_ID (Team ID 10 karakter) sebelum menjalankan, mis.:
#       APPLE_TEAM_ID=ABCDE12345 ios/build_kopel.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUNDLE_ID="id.co.kbmsolutions.presensi.rendyv2"
DISPLAY_NAME="Presensi KBM"
APPICON="AppIcon-kopel"
ARCHIVE="$ROOT/build/ios/kopel.xcarchive"

cd "$ROOT"
# Tanamkan dart-define (termasuk APP_EDITION & API key) ke konfigurasi build.
flutter build ios --release --config-only --no-codesign \
  --dart-define-from-file=.env.kopel.json

cd "$ROOT/ios"
[ -d Pods ] || pod install

xcodebuild -workspace Runner.xcworkspace -scheme Runner \
  -configuration Release -sdk iphoneos \
  -archivePath "$ARCHIVE" \
  PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
  APP_DISPLAY_NAME="$DISPLAY_NAME" \
  ASSETCATALOG_COMPILER_APPICON_NAME="$APPICON" \
  ${APPLE_TEAM_ID:+DEVELOPMENT_TEAM="$APPLE_TEAM_ID"} \
  clean archive

echo ""
echo "✓ Arsip dibuat: $ARCHIVE"
echo "Export IPA (sesuaikan ios/ExportOptions-kopel.plist dulu):"
echo "  cd ios && xcodebuild -exportArchive \\"
echo "    -archivePath \"$ARCHIVE\" \\"
echo "    -exportOptionsPlist ExportOptions-kopel.plist \\"
echo "    -exportPath \"$ROOT/build/ios/kopel-ipa\""
