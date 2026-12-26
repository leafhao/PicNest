#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Invalid release version: $VERSION" >&2
    exit 1
fi
if [ "${GITHUB_REF_TYPE:-}" = tag ] && [ "${GITHUB_REF_NAME:-}" != "v$VERSION" ]; then
    echo "Release tag must match Info.plist (v$VERSION)." >&2
    exit 1
fi

case "${PICNEST_DEVELOPER_ID:+yes}:${PICNEST_NOTARY_PROFILE:+yes}" in
    :) SIGNING_SUFFIX=-unnotarized ;;
    yes:yes) SIGNING_SUFFIX= ;;
    *)
        echo "Set both PICNEST_DEVELOPER_ID and PICNEST_NOTARY_PROFILE for a notarized release." >&2
        exit 1
        ;;
esac

STAGE=$(mktemp -d "${TMPDIR:-/tmp}/picnest-dmg.XXXXXX")
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/volume" build/distribution
./build.sh --distribution "$STAGE/volume/PicNest.app"
ln -s /Applications "$STAGE/volume/Applications"

NAME="PicNest-$VERSION-macOS-universal$SIGNING_SUFFIX.dmg"
DMG="$STAGE/$NAME"
hdiutil create -volname PicNest -srcfolder "$STAGE/volume" -fs HFS+ -format UDZO "$DMG"

if [ -n "${PICNEST_DEVELOPER_ID:-}" ]; then
    codesign --sign "$PICNEST_DEVELOPER_ID" --timestamp "$DMG"
    xcrun notarytool submit "$DMG" --keychain-profile "$PICNEST_NOTARY_PROFILE" --wait --timeout 30m
    xcrun stapler staple "$DMG"
    xcrun stapler validate "$DMG"
    codesign --verify "$DMG"
fi

hdiutil verify "$DMG"
(
    cd "$STAGE"
    shasum -a 256 "$NAME" > "$NAME.sha256"
)
mv -f "$DMG" "$DMG.sha256" build/distribution/
printf 'Created %s\n' "$PWD/build/distribution/$NAME"
