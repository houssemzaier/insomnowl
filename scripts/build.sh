#!/bin/bash
# Builds dist/Insomnowl.app, for Apple silicon and Intel, and its installer dist/Insomnowl.dmg.
# Needs Xcode, and python3 for the installer's window.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --arch arm64 --arch x86_64
products=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)

rm -rf dist
app=dist/Insomnowl.app
mkdir -p $app/Contents/{MacOS,Helpers,Resources}
cp "$products/Insomnowl" $app/Contents/MacOS/
cp "$products/insomnowl-helper" $app/Contents/Helpers/
cp Resources/Info.plist $app/Contents/
cp Resources/AppIcon.icns $app/Contents/Resources/
# The debugging symbols name the folders of the Mac that builds.
strip -S -x $app/Contents/MacOS/Insomnowl $app/Contents/Helpers/insomnowl-helper
# "-" is a signature without an Apple certificate: macOS runs it and sees any change made to it.
codesign --force --sign - $app/Contents/Helpers/insomnowl-helper
codesign --force --sign - $app
codesign --verify --strict --deep $app

[ -x .build/dmg/bin/dmgbuild ] || {
  python3 -m venv .build/dmg
  .build/dmg/bin/pip install --quiet --disable-pip-version-check --no-deps --require-hashes -r scripts/dmg-requirements.txt
}
.build/dmg/bin/dmgbuild -s scripts/dmg.py Insomnowl dist/Insomnowl.dmg
hdiutil verify -quiet dist/Insomnowl.dmg
ls -lh dist | awk 'NR > 1 {print $5, $9}'
