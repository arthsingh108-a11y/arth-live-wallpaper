#!/bin/bash
set -e

APP_NAME="Arth Live Wallpaper"
SERVICE_NAME="ArthLiveWallpaperService"
BUILD_DIR="build"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
HELPERS_DIR="${CONTENTS_DIR}/Helpers"
HELPER_BUNDLE="${HELPERS_DIR}/${SERVICE_NAME}.app"
HELPER_CONTENTS="${HELPER_BUNDLE}/Contents"
HELPER_MACOS="${HELPER_CONTENTS}/MacOS"
HELPER_RESOURCES="${HELPER_CONTENTS}/Resources"
DEST_APP="/Applications/${APP_NAME}.app"

if [ "$1" == "clean" ]; then
    echo "==> Cleaning build directory..."
    rm -rf "${BUILD_DIR}"
    echo "==> Clean complete."
    exit 0
fi

echo "==> Building ${APP_NAME} Architecture (Control App + Wallpaper Runtime Service)..."

mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}" "${HELPERS_DIR}" "${HELPER_MACOS}" "${HELPER_RESOURCES}"

# Copy Info.plist and resources for Control App
cp ArthLiveWallpaper/Resources/Info.plist "${CONTENTS_DIR}/Info.plist"
if [ -f "ArthLiveWallpaper/Resources/AppIcon.icns" ]; then
    cp "ArthLiveWallpaper/Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
fi
if [ -d "ArthLiveWallpaper/Resources/Presets" ]; then
    mkdir -p "${RESOURCES_DIR}/Presets"
    cp -R ArthLiveWallpaper/Resources/Presets/* "${RESOURCES_DIR}/Presets/"
fi

# Copy Info.plist and presets for Wallpaper Runtime Helper App
cp ArthLiveWallpaper/Resources/Helper-Info.plist "${HELPER_CONTENTS}/Info.plist"
if [ -d "ArthLiveWallpaper/Resources/Presets" ]; then
    mkdir -p "${HELPER_RESOURCES}/Presets"
    cp -R ArthLiveWallpaper/Resources/Presets/* "${HELPER_RESOURCES}/Presets/"
fi

# Select compatible macOS SDK
SDK_PATH="$(xcrun --show-sdk-path 2>/dev/null || true)"
if ! swiftc -parse-as-library -c - <<< "import SwiftUI; struct S: View { @State var x = 1; var body: some View { Text(\"\(x)\") } }" &>/dev/null; then
    for candidate in /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk /Library/Developer/CommandLineTools/SDKs/MacOSX15.2.sdk; do
        if [ -d "$candidate" ]; then
            SDK_PATH="$candidate"
            break
        fi
    done
fi
echo "==> Using SDK: ${SDK_PATH}"

# Compile Target 2: Wallpaper Runtime Service (Dedicated helper executable)
echo "==> Compiling Target 2: ${SERVICE_NAME} (Background Service Agent)..."
swiftc -O -parse-as-library -sdk "${SDK_PATH}" \
    -D SERVICE_TARGET \
    ArthLiveWallpaper/Models/*.swift \
    ArthLiveWallpaper/Services/*.swift \
    ArthLiveWallpaper/Managers/*.swift \
    ArthLiveWallpaper/Engine/*.swift \
    ArthLiveWallpaper/App/MenuBarManager.swift \
    ArthLiveWallpaper/Service/*.swift \
    -o "${HELPER_MACOS}/${SERVICE_NAME}"

# Also copy service binary for direct fallback invocation
cp "${HELPER_MACOS}/${SERVICE_NAME}" "${MACOS_DIR}/${SERVICE_NAME}"
cp "${HELPER_MACOS}/${SERVICE_NAME}" "${HELPERS_DIR}/${SERVICE_NAME}"

# Compile Target 1: Control App (UI and User Configuration)
echo "==> Compiling Target 1: ${APP_NAME} (Main Control App)..."
swiftc -O -parse-as-library -sdk "${SDK_PATH}" \
    ArthLiveWallpaper/Models/*.swift \
    ArthLiveWallpaper/Services/*.swift \
    ArthLiveWallpaper/Managers/*.swift \
    ArthLiveWallpaper/Engine/*.swift \
    ArthLiveWallpaper/Views/*.swift \
    ArthLiveWallpaper/App/*.swift \
    -o "${MACOS_DIR}/${APP_NAME}"

# Ad-hoc sign helper and main bundle
echo "==> Signing bundles..."
codesign -s - --force --deep --entitlements ArthLiveWallpaper/Resources/ArthLiveWallpaper.entitlements "${HELPER_BUNDLE}"
codesign -s - --force --deep --entitlements ArthLiveWallpaper/Resources/ArthLiveWallpaper.entitlements "${APP_BUNDLE}"

echo "==> Build successful: ${APP_BUNDLE}"

# Install to /Applications if requested
if [ "$1" == "install" ]; then
    echo "==> Installing to ${DEST_APP}..."
    killall "${APP_NAME}" 2>/dev/null || true
    killall "${SERVICE_NAME}" 2>/dev/null || true
    sleep 0.5
    rm -rf "${DEST_APP}"
    cp -R "${APP_BUNDLE}" "${DEST_APP}"
    xattr -cr "${DEST_APP}"
    codesign -s - --force --deep --entitlements ArthLiveWallpaper/Resources/ArthLiveWallpaper.entitlements "${DEST_APP}/Contents/Helpers/${SERVICE_NAME}.app"
    codesign -s - --force --deep --entitlements ArthLiveWallpaper/Resources/ArthLiveWallpaper.entitlements "${DEST_APP}"
    
    # Register with LaunchServices
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "${DEST_APP}/Contents/Helpers/${SERVICE_NAME}.app"
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "${DEST_APP}"
    echo "==> Installed successfully to ${DEST_APP}!"

    echo "==> Launching ${APP_NAME} from /Applications..."
    open "${DEST_APP}"
elif [ "$1" == "run" ]; then
    echo "==> Launching ${APP_NAME}..."
    open "${APP_BUNDLE}"
fi
