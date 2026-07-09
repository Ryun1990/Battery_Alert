#!/bin/sh
set -eu

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build/installer"
PAYLOAD_DIR="$BUILD_DIR/payload"
SCRIPTS_DIR="$BUILD_DIR/scripts"
PKG_PATH="$BUILD_DIR/Battery_Alert.pkg"
HELPER_SRC="$ROOT_DIR/Installer/Helper/BatteryAlertWakeHelper.swift"
HELPER_BIN="$PAYLOAD_DIR/Library/PrivilegedHelperTools/com.asa.BatteryAlertWakeHelper"
PLIST_SRC="$ROOT_DIR/Installer/LaunchDaemons/com.asa.BatteryAlertWakeHelper.plist"

# Paket immer aus einem frischen Staging-Verzeichnis bauen.
rm -rf "$BUILD_DIR"
mkdir -p "$PAYLOAD_DIR/Applications"
mkdir -p "$PAYLOAD_DIR/Library/PrivilegedHelperTools"
mkdir -p "$PAYLOAD_DIR/Library/LaunchDaemons"
mkdir -p "$SCRIPTS_DIR"

xattr -cr "$ROOT_DIR/Battery_Alert" 2>/dev/null || true

# App ohne Developer-ID-Signatur bauen; anschließend wird ad-hoc signiert.
xcodebuild \
    -project "$ROOT_DIR/Battery_Alert.xcodeproj" \
    -scheme "Battery_Alert" \
    -configuration Release \
    -derivedDataPath "$BUILD_DIR/DerivedData" \
    CODE_SIGNING_ALLOWED=NO \
    build

APP_PATH="$BUILD_DIR/DerivedData/Build/Products/Release/Battery_Alert.app"
if [ ! -d "$APP_PATH" ]; then
    echo "Built app not found at $APP_PATH" >&2
    exit 1
fi

CLEAN_APP_PATH="$BUILD_DIR/clean/Battery_Alert.app"
mkdir -p "$BUILD_DIR/clean"
ditto --norsrc --noextattr "$APP_PATH" "$CLEAN_APP_PATH"
APP_PATH="$CLEAN_APP_PATH"

xattr -cr "$APP_PATH" 2>/dev/null || true
find "$APP_PATH" -name ".DS_Store" -delete
dot_clean "$APP_PATH" 2>/dev/null || true
if [ -f "$ROOT_DIR/Battery_Alert.entitlements" ]; then
    codesign --force --sign - --entitlements "$ROOT_DIR/Battery_Alert.entitlements" --timestamp=none "$APP_PATH"
else
    codesign --force --sign - --timestamp=none "$APP_PATH"
fi

ditto "$APP_PATH" "$PAYLOAD_DIR/Applications/Battery_Alert.app"
xattr -cr "$PAYLOAD_DIR/Applications/Battery_Alert.app" 2>/dev/null || true
find "$PAYLOAD_DIR/Applications/Battery_Alert.app" -name ".DS_Store" -delete
dot_clean "$PAYLOAD_DIR/Applications/Battery_Alert.app" 2>/dev/null || true

# Der Wake-Helper wird als Root-LaunchDaemon installiert.
mkdir -p "$BUILD_DIR/ModuleCache"
swiftc -module-cache-path "$BUILD_DIR/ModuleCache" "$HELPER_SRC" -O -o "$HELPER_BIN"
cp "$PLIST_SRC" "$PAYLOAD_DIR/Library/LaunchDaemons/"
cp "$ROOT_DIR/Installer/scripts/postinstall" "$SCRIPTS_DIR/postinstall"
chmod +x "$SCRIPTS_DIR/postinstall"

pkgbuild \
    --root "$PAYLOAD_DIR" \
    --scripts "$SCRIPTS_DIR" \
    --identifier "ASA.Battery-Alert" \
    --version "1.0" \
    --install-location "/" \
    "$PKG_PATH"

echo "$PKG_PATH"
