#!/bin/bash
# Build TrustDrop without an Xcode project. Uses the standalone Command Line Tools
# toolchain so it also works when the full Xcode license has not been accepted.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
WORKSPACE_DIR="$(cd "$PROJECT_DIR/.." && pwd)"
APP_NAME="安心打开"
APP_PATH="${1:-$WORKSPACE_DIR/$APP_NAME.app}"
BUILD_DIR="$PROJECT_DIR/build"
CLT_DIR="/Library/Developer/CommandLineTools"
SWIFTC="$CLT_DIR/usr/bin/swiftc"
SDK="$CLT_DIR/SDKs/MacOSX.sdk"
MIN_MACOS="13.0"

if [[ ! -x "$SWIFTC" ]]; then
  echo "找不到 $SWIFTC" >&2
  exit 1
fi
if [[ ! -d "$SDK" ]]; then
  echo "找不到 Command Line Tools SDK：$SDK" >&2
  exit 1
fi

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR/arch" "$BUILD_DIR/obj"

SOURCES=(
  "$PROJECT_DIR/Sources/TrustCore.swift"
  "$PROJECT_DIR/Sources/SelfTest.swift"
  "$PROJECT_DIR/Sources/UI.swift"
  "$PROJECT_DIR/Sources/main.swift"
)

ARCHS=(${ARCHS:-arm64 x86_64})
SLICES=()

for ARCH in "${ARCHS[@]}"; do
  echo "编译 $ARCH …"
  SLICES+=("$BUILD_DIR/TrustDrop-$ARCH")
  "$SWIFTC" \
    -sdk "$SDK" \
    -target "$ARCH-apple-macos$MIN_MACOS" \
    -swift-version 5 \
    -O \
    -module-name TrustDrop \
    -framework AppKit \
    -framework UniformTypeIdentifiers \
    "${SOURCES[@]}" \
    -o "$BUILD_DIR/TrustDrop-$ARCH"
done

echo "合并通用二进制 …"
lipo -create "${SLICES[@]}" -output "$BUILD_DIR/TrustDrop"

echo "组装应用包 …"
rm -rf "$APP_PATH"
mkdir -p "$APP_PATH/Contents/MacOS" "$APP_PATH/Contents/Resources"
cp "$BUILD_DIR/TrustDrop" "$APP_PATH/Contents/MacOS/TrustDrop"
cp "$PROJECT_DIR/Resources/Info.plist" "$APP_PATH/Contents/Info.plist"
cp "$PROJECT_DIR/Resources/AppIcon.icns" "$APP_PATH/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP_PATH/Contents/PkgInfo"
chmod +x "$APP_PATH/Contents/MacOS/TrustDrop"
chmod 644 "$APP_PATH/Contents/Info.plist"

plutil -lint "$APP_PATH/Contents/Info.plist" >/dev/null

echo "临时签名（ad-hoc）…"
codesign --force --sign - --timestamp=none "$APP_PATH" >/dev/null
codesign --verify --deep --strict --verbose=2 "$APP_PATH" 2>&1 | tail -2

echo "完成：$APP_PATH"
