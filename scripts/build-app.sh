#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

# Version and build number: VERSION=1.0.0 BUILD=100 ./scripts/build-app.sh
VERSION="${VERSION:-1.0.0}"
BUILD="${BUILD:-100}"
# They go into Info.plist as written, so refuse anything but dotted numbers.
if ! [[ "$VERSION" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
  echo "error: VERSION must look like 1.2.3, got '$VERSION'" >&2
  exit 1
fi
if ! [[ "$BUILD" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
  echo "error: BUILD must be a number such as 102, got '$BUILD'" >&2
  exit 1
fi
# UNIVERSAL=1 builds for Apple silicon and Intel together.
ARCH_FLAGS=()
if [ "${UNIVERSAL:-0}" = "1" ]; then
  ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi

echo "==> Building xclock ${VERSION} (${BUILD}, release)..."
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}

BIN_DIR="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"
EXECUTABLE="$BIN_DIR/xclock"
APP_DIR="$ROOT_DIR/build/xclock.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$EXECUTABLE" "$MACOS_DIR/xclock"
chmod +x "$MACOS_DIR/xclock"

# Copy bundled resources (both direct resource and SwiftPM .bundle if generated)
cp "$ROOT_DIR/Sources/xclock/Resources/china_holidays.json" "$RESOURCES_DIR/china_holidays.json"
cp "$ROOT_DIR/Sources/xclock/Resources/solar_terms.json" "$RESOURCES_DIR/solar_terms.json"
cp "$ROOT_DIR/Sources/xclock/Resources/timezone_names.json" "$RESOURCES_DIR/timezone_names.json"
if [ -d "$BIN_DIR/xclock_xclock.bundle" ]; then
  cp -R "$BIN_DIR/xclock_xclock.bundle" "$RESOURCES_DIR/"
fi

# App icons: AppIcon.icns (灵感时钟) is the bundle icon; the others can be picked in Settings > General.
echo "==> Copying app icons..."
cp "$ROOT_DIR"/Sources/xclock/Resources/AppIcons/*.icns "$RESOURCES_DIR/"

# Write Info.plist with LSUIElement & EventKit usage descriptions
cat > "$CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>xclock</string>
    <key>CFBundleExecutable</key>
    <string>xclock</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.netxvul.xclock</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>xclock</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD}</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>xclock 需要读取您的 macOS 日历，以便在菜单栏日历面板中按所选时区显示每日日程与会议提醒。</string>
    <key>NSCalendarsUsageDescription</key>
    <string>xclock 需要读取您的 macOS 日历，以便在菜单栏日历面板中显示每日日程。</string>
    <key>NSRemindersFullAccessUsageDescription</key>
    <string>xclock 需要访问您的 macOS 提醒事项，以便在日历面板中查看、勾选完成或快速新建提醒。</string>
    <key>NSRemindersUsageDescription</key>
    <string>xclock 需要访问您的 macOS 提醒事项，以便在日历面板中管理每日待办。</string>
</dict>
</plist>
PLIST
plutil -lint -s "$CONTENTS_DIR/Info.plist"

echo "==> Ad-hoc code signing xclock.app..."
codesign --force --deep --sign - "$APP_DIR"

echo "==> Done! App bundle created at: $APP_DIR"
echo "    Run with: open \"$APP_DIR\""
