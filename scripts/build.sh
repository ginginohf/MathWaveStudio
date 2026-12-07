#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
app="dist/MathWave Studio.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/cache
swiftc -enable-bare-slash-regex -swift-version 5 -O -module-cache-path .build/cache Sources/*.swift -o "$app/Contents/MacOS/MathWaveStudio"
cp Info.plist "$app/Contents/"
cp -R Demos "$app/Contents/Resources/"
if test -f Icon.icns; then cp Icon.icns "$app/Contents/Resources/"; fi
ln -sf 'MathWave Studio.app/Contents/MacOS/MathWaveStudio' dist/mathwave-cli
xattr -cr "$app"
codesign --force --sign - "$app"
