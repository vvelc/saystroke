#!/bin/bash
# Builds build/Saystroke.app with SwiftPM (no Xcode GUI needed) and signs it.
# Signing: uses $SIGN_IDENTITY if set; otherwise the first "Apple Development" identity in the
# keychain (stable signature, so macOS keeps the Accessibility/mic permissions across rebuilds);
# otherwise ad-hoc ("-"), which makes macOS ask for Accessibility again after every rebuild.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Saystroke"

# Assemble and sign outside ~/Documents: its file-provider metadata breaks codesign.
STAGE=$(mktemp -d)
APP=$STAGE/Saystroke.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Saystroke"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources/profiles"
cp profiles/*.json "$APP/Contents/Resources/profiles/"
for l in Resources/*.lproj; do [ -d "$l" ] && cp -R "$l" "$APP/Contents/Resources/"; done
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"

if [ -z "${SIGN_IDENTITY:-}" ]; then
  SIGN_IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null \
    | awk '/Apple Development/ {print $2; exit}')
  SIGN_IDENTITY=${SIGN_IDENTITY:--}
fi
xattr -cr "$APP"
codesign --force --sign "$SIGN_IDENTITY" --identifier com.saystroke.app "$APP"
codesign --verify --verbose=1 "$APP"
mkdir -p build && rm -rf build/Saystroke.app && ditto "$APP" build/Saystroke.app && rm -rf "$STAGE"
codesign --verify build/Saystroke.app
echo "Listo: $PWD/build/Saystroke.app  (firmado con: $SIGN_IDENTITY)"
