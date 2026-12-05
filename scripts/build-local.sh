#!/bin/bash
# LOCAL (leovvay): builds the local/leovvay branch the way scripts/build-release.sh
# builds the DMG app (Release archive, ad-hoc signature with an identifier-based
# designated requirement, unsandboxed distribution entitlements, Sparkle signed
# inside-out), without making a DMG, touching appcast.xml or installing anything.
#
#   bash scripts/build-local.sh [output-dir]     (default: build/local)
set -euo pipefail

APP_NAME="Clipbara"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${1:-${PROJECT_DIR}/build/local}"
WORK_DIR="$(mktemp -d /tmp/clipbara-local-build.XXXXXX)"
ARCHIVE_PATH="${WORK_DIR}/${APP_NAME}.xcarchive"
DIST_ENTITLEMENTS="${PROJECT_DIR}/Clipbara/Clipbara-Distribution.entitlements"
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

cd "${PROJECT_DIR}"
xcodegen generate
xcodebuild archive \
    -project "${APP_NAME}.xcodeproj" \
    -scheme "${APP_NAME}" \
    -configuration Release \
    -archivePath "${ARCHIVE_PATH}" \
    -derivedDataPath "${WORK_DIR}/DerivedData" \
    CODE_SIGN_IDENTITY="-" \
    CODE_SIGNING_ALLOWED=YES \
    ONLY_ACTIVE_ARCH=NO \
    | tail -3

APP="${WORK_DIR}/${APP_NAME}.app"
cp -R "${ARCHIVE_PATH}/Products/Applications/${APP_NAME}.app" "${APP}"

# Inside-out, as in build-release.sh: Sparkle's XPC services, Autoupdate and
# Updater.app, the framework, then the app.
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "${APP}/Contents/Info.plist")
SPARKLE_FW="${APP}/Contents/Frameworks/Sparkle.framework/Versions/B"
for xpc in "${SPARKLE_FW}/XPCServices/"*.xpc; do
    codesign --force --sign - --preserve-metadata=entitlements "$xpc"
done
codesign --force --sign - "${SPARKLE_FW}/Autoupdate"
codesign --force --sign - "${SPARKLE_FW}/Updater.app"
codesign --force --sign - "${APP}/Contents/Frameworks/Sparkle.framework"
codesign --force --sign - --requirements "=designated => identifier \"${BUNDLE_ID}\"" \
    --entitlements "${DIST_ENTITLEMENTS}" "${APP}"

codesign -vvv --deep "${APP}"
codesign -d -r- "${APP}" 2>&1 | grep designated

mkdir -p "${OUT_DIR}"
rm -rf "${OUT_DIR}/${APP_NAME}.app"
ditto "${APP}" "${OUT_DIR}/${APP_NAME}.app"
rm -rf "${WORK_DIR}"
echo "Built ${OUT_DIR}/${APP_NAME}.app"
