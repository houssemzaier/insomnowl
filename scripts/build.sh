#!/bin/bash
# Builds dist/Insomnowl.app, for Apple silicon and Intel, and its installer dist/Insomnowl.dmg.
# Needs Xcode, nothing else.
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

# The installer: a disk image whose window shows the owl, an arrow and the Applications folder. dmg-layout.DS_Store
# places them on the background; to move something, arrange a writable copy of the image in Finder and keep its .DS_Store.
work=$(mktemp -d)
trap 'hdiutil detach -quiet "$work/volume" 2> /dev/null || true; rm -rf "$work"' EXIT
mkdir "$work/disk" "$work/volume"
cp -R $app "$work/disk"
ln -s /Applications "$work/disk/Applications"
cp Resources/dmg-layout.DS_Store "$work/disk/.DS_Store"
tiffutil -cathidpicheck Resources/dmg-background.png Resources/dmg-background@2x.png -out "$work/disk/.background.tiff" 2> /dev/null
cp Resources/AppIcon.icns "$work/disk/.VolumeIcon.icns"
hdiutil create -quiet -volname Insomnowl -srcfolder "$work/disk" -fs HFS+ -format UDRW "$work/writable.dmg"
# Only a mounted disk can be told that it has its own icon.
hdiutil attach -quiet -nobrowse -mountpoint "$work/volume" "$work/writable.dmg"
xattr -wx com.apple.FinderInfo "$(printf '%016d04%046d' 0 0)" "$work/volume"
hdiutil detach -quiet "$work/volume"
hdiutil convert -quiet "$work/writable.dmg" -format ULFO -o dist/Insomnowl.dmg
hdiutil verify -quiet dist/Insomnowl.dmg
du -h dist/Insomnowl.dmg
