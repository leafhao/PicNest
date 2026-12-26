#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
MODE=${1:-}
if [ "$MODE" = "--distribution" ]; then
    if [ "$#" -ne 2 ] || [ -e "$2" ]; then
        echo "Usage: ./build.sh --distribution <new-app-path>" >&2
        exit 1
    fi
    APP=$2
else
    if [ -n "$MODE" ] && [ "$MODE" != "--install" ]; then
        echo "Usage: ./build.sh [--install]" >&2
        exit 1
    fi
    APP="$PWD/build/PicNest.app"
fi
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if [ "$MODE" = "--distribution" ]; then
    BINARIES=()
    MIN_MACOS=$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' Info.plist)
    for ARCH in arm64 x86_64; do
        TRIPLE="$ARCH-apple-macosx$MIN_MACOS"
        xcrun swift build --build-system native -c release --triple "$TRIPLE"
        BIN_DIR=$(xcrun swift build --build-system native -c release --triple "$TRIPLE" --show-bin-path)
        BINARIES+=("$BIN_DIR/LeafImage")
    done
    xcrun lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/PicNest.new"
    ARCHS=$(xcrun lipo -archs "$APP/Contents/MacOS/PicNest.new")
    case "$ARCHS" in
        "arm64 x86_64"|"x86_64 arm64") ;;
        *) echo "Expected both Mac architectures, found: $ARCHS" >&2; exit 1 ;;
    esac
else
    xcrun swift build --build-system native -c release
    BIN_DIR=$(xcrun swift build --build-system native -c release --show-bin-path)
    cp "$BIN_DIR/LeafImage" "$APP/Contents/MacOS/PicNest.new"
fi
mv -f "$APP/Contents/MacOS/PicNest.new" "$APP/Contents/MacOS/PicNest"
cp Info.plist "$APP/Contents/Info.plist"
# Optional local-only identity overrides preserve an existing installation.
if [ "$MODE" != "--distribution" ] && [ -f .local-build.plist ]; then
    LOCAL_BUNDLE_ID=$(/usr/libexec/PlistBuddy -c 'Print :BundleIdentifier' .local-build.plist)
    LOCAL_KEYCHAIN_SERVICE=$(/usr/libexec/PlistBuddy -c 'Print :KeychainService' .local-build.plist)
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $LOCAL_BUNDLE_ID" "$APP/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Add :PicNestKeychainService string $LOCAL_KEYCHAIN_SERVICE" "$APP/Contents/Info.plist"
fi
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")
mkdir -p Resources
cat Sources/LeafImage/PicNestArtwork.swift scripts/make-icon.swift > build/make-picnest-icon.swift
xcrun swift build/make-picnest-icon.swift build/PicNest.iconset
iconutil -c icns build/PicNest.iconset -o Resources/PicNestIcon.icns
cp Resources/PicNestIcon.icns "$APP/Contents/Resources/PicNestIcon.icns"
if [ "$MODE" = "--distribution" ]; then
    if [ -n "${PICNEST_DEVELOPER_ID:-}" ]; then
        codesign --force --sign "$PICNEST_DEVELOPER_ID" --identifier "$BUNDLE_ID" --options runtime --timestamp "$APP"
    else
        codesign --force --sign - --identifier "$BUNDLE_ID" "$APP"
    fi
    codesign --verify --strict --all-architectures "$APP"
    echo "$APP"
    exit 0
fi
SIGNING_IDENTITY="${PICNEST_SIGN_IDENTITY:-${LEAFIMAGE_SIGN_IDENTITY:-}}"
if [ -z "$SIGNING_IDENTITY" ] && [ -f .signing-identity ]; then
    SIGNING_IDENTITY=$(cat .signing-identity)
fi
SIGNING_IDENTITY=$(xcrun swift scripts/signing-identity.swift "$SIGNING_IDENTITY")
codesign --force --sign "$SIGNING_IDENTITY" --identifier "$BUNDLE_ID" "$APP"
codesign --verify --strict "$APP"
printf '%s\n' "$SIGNING_IDENTITY" > .signing-identity
if [ "${1:-}" = "--install" ]; then
    if pgrep -x LeafImage >/dev/null || pgrep -x PicNest >/dev/null; then
        echo "PicNest 或旧版 LeafImage 正在运行，请退出后再安装。" >&2
        exit 1
    fi
    mkdir -p build/previous
    for NAME in LeafImage PicNest; do
        if [ -d "/Applications/$NAME.app" ]; then
            ditto "/Applications/$NAME.app" "build/previous/$NAME-$(date +%Y%m%d-%H%M%S).app"
        fi
    done
    # Replace the bundle on a fresh inode and retire the old display-name path.
    # Bundle identifier, signing identity, defaults and Keychain service stay stable.
    INSTALL_STAGE=$(mktemp -d /Applications/.PicNest-install.XXXXXX)
    ditto "$APP" "$INSTALL_STAGE/PicNest.app"
    for NAME in LeafImage PicNest; do
        if [ -d "/Applications/$NAME.app" ]; then
            mv "/Applications/$NAME.app" "$INSTALL_STAGE/previous-$NAME.app"
        fi
    done
    if ! mv "$INSTALL_STAGE/PicNest.app" /Applications/PicNest.app; then
        for NAME in LeafImage PicNest; do
            if [ -d "$INSTALL_STAGE/previous-$NAME.app" ]; then
                mv "$INSTALL_STAGE/previous-$NAME.app" "/Applications/$NAME.app"
            fi
        done
        exit 1
    fi
    rm -rf "$INSTALL_STAGE"
    open /Applications/PicNest.app
fi
echo "$APP"
