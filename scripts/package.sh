#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="${APP_NAME:-YovaFlash}"
BUNDLE_ID="${BUNDLE_ID:-local.yova.flash}"
PKG_ID="${PKG_ID:-local.yova.flash.pkg}"
VERSION="${VERSION:-1.0}"

APP="$ROOT/build/$APP_NAME.app"
PKGROOT="$ROOT/build/pkgroot"
PKG="$ROOT/build/$APP_NAME.pkg"

if [ ! -d "$APP" ]; then
    echo "Run 'make' before 'make package'." >&2
    exit 1
fi

/usr/bin/plutil -lint "$APP/Contents/Info.plist"
PLIST_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")"
if [ "$PLIST_ID" != "$BUNDLE_ID" ]; then
    echo "Bundle identifier mismatch: $PLIST_ID (expected $BUNDLE_ID)" >&2
    exit 1
fi

# Ad-hoc signing keeps the locally built app launchable without a Developer ID.
# This is not notarization and does not grant any private API entitlement.
if [ -x /usr/bin/codesign ]; then
    /usr/bin/codesign --force --sign - "$APP"
fi

rm -rf "$PKGROOT"
mkdir -p "$PKGROOT"
cp -R "$APP" "$PKGROOT/"

/usr/bin/pkgbuild \
    --root "$PKGROOT" \
    --identifier "$PKG_ID" \
    --version "$VERSION" \
    --install-location /Applications \
    "$PKG"

echo "Created $PKG"
