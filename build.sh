#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
xcrun swift build --build-system native -c release
BIN_DIR=$(xcrun swift build --build-system native -c release --show-bin-path)
APP="$PWD/build/PicNest.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/LeafImage" "$APP/Contents/MacOS/PicNest.new"
mv -f "$APP/Contents/MacOS/PicNest.new" "$APP/Contents/MacOS/PicNest"
cp Info.plist "$APP/Contents/Info.plist"
# Optional local-only identity overrides preserve an existing installation.
if [ -f .local-build.plist ]; then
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
