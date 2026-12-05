#!/bin/bash
# Builds build/Saystroke.app with SwiftPM (no Xcode GUI needed) and signs it.
# Signing: uses $SIGN_IDENTITY if set; otherwise the first "Apple Development" identity in the
# keychain (stable signature, so macOS keeps the Accessibility/mic permissions across rebuilds);
# otherwise ad-hoc ("-"), which makes macOS ask for Accessibility again after every rebuild.
# Public builds: SIGN_IDENTITY=- (ad hoc) or a "Developer ID Application" identity, never your
# personal Apple Development one (its name carries your email). UNIVERSAL=1 builds arm64 + x86_64.
set -euo pipefail
cd "$(dirname "$0")"

ARCH_ARGS=()
[ "${UNIVERSAL:-0}" = 1 ] && ARCH_ARGS=(--arch arm64 --arch x86_64)
swift build -c release ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"}
BIN="$(swift build -c release ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"} --show-bin-path)/Saystroke"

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
# Hardened runtime + entitlements: what notarization requires; harmless for local builds.
TS=--timestamp=none; [ "${NOTARIZE:-0}" = 1 ] && TS=--timestamp   # notarization needs a secure timestamp
codesign --force --options runtime "$TS" --entitlements Resources/Saystroke.entitlements \
  --sign "$SIGN_IDENTITY" --identifier com.saystroke.app "$APP"
codesign --verify --verbose=1 "$APP"
mkdir -p build && rm -rf build/Saystroke.app && ditto "$APP" build/Saystroke.app && rm -rf "$STAGE"
codesign --verify build/Saystroke.app
echo "Listo: $PWD/build/Saystroke.app  (firmado con: $SIGN_IDENTITY)"
