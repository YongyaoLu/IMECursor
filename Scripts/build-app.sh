#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_DIR="$DIST_DIR/IMECursor.app"
CONTENTS_DIR="$APP_DIR/Contents"
BUILD_DIR="$(mktemp -d /tmp/imecursor-app-build.XXXXXX)"
VERSION="${1:-1.0.0}"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"

trap 'rm -rf "$BUILD_DIR"' EXIT

echo "==> 编译 arm64 版本"
swiftc -O \
  -target arm64-apple-macosx13.0 \
  -sdk "$SDK_PATH" \
  -o "$BUILD_DIR/IMECursor-arm64" \
  "$ROOT_DIR/Sources/IMECursor/main.swift" \
  -framework Cocoa -framework Carbon

echo "==> 编译 x86_64 版本"
swiftc -O \
  -target x86_64-apple-macosx13.0 \
  -sdk "$SDK_PATH" \
  -o "$BUILD_DIR/IMECursor-x86_64" \
  "$ROOT_DIR/Sources/IMECursor/main.swift" \
  -framework Cocoa -framework Carbon

echo "==> 合并为 Universal Binary"
lipo -create \
  "$BUILD_DIR/IMECursor-arm64" \
  "$BUILD_DIR/IMECursor-x86_64" \
  -output "$BUILD_DIR/IMECursor"

echo "==> 创建 IMECursor.app"
rm -rf "$APP_DIR"
mkdir -p "$CONTENTS_DIR/MacOS" "$CONTENTS_DIR/Resources"
cp "$BUILD_DIR/IMECursor" "$CONTENTS_DIR/MacOS/IMECursor"
chmod +x "$CONTENTS_DIR/MacOS/IMECursor"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$CONTENTS_DIR/Resources/AppIcon.icns"

cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>IMECursor</string>
    <key>CFBundleExecutable</key>
    <string>IMECursor</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.github.yongyaolu.imecursor</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>IMECursor</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

plutil -lint "$CONTENTS_DIR/Info.plist"

echo "==> Ad-hoc 签名"
codesign --sign - --force --deep "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

echo "==> 打包"
rm -f "$DIST_DIR/IMECursor-app.zip"
ditto -c -k --sequesterRsrc --keepParent \
  "$APP_DIR" "$DIST_DIR/IMECursor-app.zip"

echo ""
echo "✅ 打包完成"
echo "应用：$APP_DIR"
echo "分发包：$DIST_DIR/IMECursor-app.zip"
lipo -info "$CONTENTS_DIR/MacOS/IMECursor"
