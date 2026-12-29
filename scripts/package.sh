#!/bin/bash
# Package the already-built TrustDrop.app into a DMG and a ZIP under TrustDrop/dist.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
WORKSPACE_DIR="$(cd "$PROJECT_DIR/.." && pwd)"
APP_NAME="安心打开"
APP_SOURCE="$WORKSPACE_DIR/$APP_NAME.app"
DIST_DIR="$PROJECT_DIR/dist"
STAGE_DIR="$PROJECT_DIR/build/package"

if [[ ! -d "$APP_SOURCE" ]]; then
  echo "找不到 $APP_SOURCE，请先运行 $SCRIPT_DIR/build.sh" >&2
  exit 1
fi

echo "验证应用签名与自测 …"
codesign --verify --deep --strict "$APP_SOURCE"
"$APP_SOURCE/Contents/MacOS/TrustDrop" --self-test >/dev/null

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_SOURCE/Contents/Info.plist")"
DMG="$DIST_DIR/TrustDrop-${VERSION}-macOS.dmg"
ZIP="$DIST_DIR/TrustDrop-${VERSION}-macOS.zip"

rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/dmg" "$DIST_DIR"
STAGE_APP="$STAGE_DIR/dmg/$APP_NAME.app"

echo "准备干净的发布副本 …"
ditto "$APP_SOURCE" "$STAGE_APP"
xattr -dr com.apple.quarantine "$STAGE_APP" 2>/dev/null || true
codesign --verify --deep --strict "$STAGE_APP"
ln -s /Applications "$STAGE_DIR/dmg/Applications"

rm -f "$DMG" "$ZIP"

echo "生成 ZIP …"
ditto -c -k --keepParent --norsrc --noextattr "$STAGE_APP" "$ZIP"

echo "生成 DMG …"
hdiutil create -quiet \
  -volname "$APP_NAME $VERSION" \
  -srcfolder "$STAGE_DIR/dmg" \
  -ov -format UDZO \
  "$DMG"

echo "校验发布包 …"
unzip -tq "$ZIP" >/dev/null
hdiutil verify -quiet "$DMG"

echo "完成："
echo "  $DMG"
echo "  $ZIP"
shasum -a 256 "$DMG" "$ZIP"
