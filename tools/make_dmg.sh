#!/bin/bash
# Builds build/Saystroke-<version>.dmg from build/Saystroke.app (run ./build.sh first).
# For a public release, sign without your personal certificate: SIGN_IDENTITY=- ./build.sh
# Needs dmgbuild: python3 -m pip install dmgbuild
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" build/Saystroke.app/Contents/Info.plist)
OUT="build/Saystroke-$VERSION.dmg"
rm -f "$OUT"
"${PYTHON:-python3}" -m dmgbuild -s tools/dmg_settings.py -D app=build/Saystroke.app "Saystroke" "$OUT"
echo "Listo: $PWD/$OUT"
