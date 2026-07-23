#!/bin/bash

set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
cd "$SCRIPT_DIR"

CONFIGURATION=${CONFIGURATION:-release}
MACOS_DEPLOYMENT_TARGET=${MACOS_DEPLOYMENT_TARGET:-14.0}
SIGNING_IDENTITY=${CODESIGN_IDENTITY:--}
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
DIST_DIR="$SCRIPT_DIR/dist"
BUILD_DIR=$(mktemp -d /private/tmp/empty-bar-swift-build.XXXXXX)
STAGING_DIR=$(mktemp -d /private/tmp/empty-bar-app-build.XXXXXX)
VERIFY_DIR=$(mktemp -d /private/tmp/empty-bar-app-verify.XXXXXX)
APP_DIR="$STAGING_DIR/Empty Bar.app"
ZIP_PATH="$DIST_DIR/Empty-Bar-$VERSION-macOS-universal.zip"
CHECKSUM_PATH="$DIST_DIR/SHA256SUMS.txt"

cleanup() {
    rm -rf "$BUILD_DIR" "$STAGING_DIR" "$VERIFY_DIR"
}
trap cleanup EXIT

build_architecture() {
    local architecture=$1
    local triple="$architecture-apple-macosx$MACOS_DEPLOYMENT_TARGET"
    local scratch_path="$BUILD_DIR/$architecture"

    swift build \
        -c "$CONFIGURATION" \
        --product MenuBarManager \
        --triple "$triple" \
        --scratch-path "$scratch_path"

    swift build \
        -c "$CONFIGURATION" \
        --triple "$triple" \
        --scratch-path "$scratch_path" \
        --show-bin-path
}

ARM64_BIN_DIR=$(build_architecture arm64 | tail -1)
X86_64_BIN_DIR=$(build_architecture x86_64 | tail -1)

mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"
mkdir -p "$DIST_DIR"

lipo -create \
    "$ARM64_BIN_DIR/MenuBarManager" \
    "$X86_64_BIN_DIR/MenuBarManager" \
    -output "$APP_DIR/Contents/MacOS/MenuBarManager"
chmod 755 "$APP_DIR/Contents/MacOS/MenuBarManager"

install -m 644 "$SCRIPT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
install -m 644 "$SCRIPT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
install -m 644 "$SCRIPT_DIR/THIRD_PARTY_NOTICES.md" "$APP_DIR/Contents/Resources/THIRD_PARTY_NOTICES.md"

xattr -cr "$APP_DIR"

CODESIGN_ARGUMENTS=(
    --force
    --deep
    --sign "$SIGNING_IDENTITY"
    --entitlements "$SCRIPT_DIR/Resources/MenuBarManager.entitlements"
)

if [[ "$SIGNING_IDENTITY" == "-" ]]; then
    CODESIGN_ARGUMENTS+=(
        --requirements '=designated => identifier "dev.limingrui.menubarmanager"'
    )
else
    CODESIGN_ARGUMENTS+=(--options runtime --timestamp)
fi

codesign "${CODESIGN_ARGUMENTS[@]}" "$APP_DIR"

codesign --verify --deep --strict "$APP_DIR"
codesign -dvv "$APP_DIR" 2>&1 | grep -E 'Identifier=|Authority=|TeamIdentifier=' || true
file "$APP_DIR/Contents/MacOS/MenuBarManager"
lipo "$APP_DIR/Contents/MacOS/MenuBarManager" -verify_arch arm64 x86_64

ditto \
    --norsrc \
    --noextattr \
    -c -k --keepParent \
    "$APP_DIR" \
    "$ZIP_PATH"

if [[ -n "${APPLE_NOTARY_PROFILE:-}" && "$SIGNING_IDENTITY" != "-" ]]; then
    xcrun notarytool submit \
        "$ZIP_PATH" \
        --keychain-profile "$APPLE_NOTARY_PROFILE" \
        --wait
    xcrun stapler staple "$APP_DIR"
    ditto \
        --norsrc \
        --noextattr \
        -c -k --keepParent \
        "$APP_DIR" \
        "$ZIP_PATH"
fi

ditto -x -k "$ZIP_PATH" "$VERIFY_DIR"
codesign --verify --deep --strict "$VERIFY_DIR/Empty Bar.app"
lipo "$VERIFY_DIR/Empty Bar.app/Contents/MacOS/MenuBarManager" -verify_arch arm64 x86_64

(
    cd "$DIST_DIR"
    shasum -a 256 "$(basename "$ZIP_PATH")" > "$(basename "$CHECKSUM_PATH")"
)

printf 'APP=%s\n' "$VERIFY_DIR/Empty Bar.app"
printf 'ZIP=%s\n' "$ZIP_PATH"
printf 'SHA256=%s\n' "$CHECKSUM_PATH"
