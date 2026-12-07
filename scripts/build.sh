#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build dist
stage=$(mktemp -d /private/tmp/mathwave-build.XXXXXX)
app="$stage/MathWave Studio.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/cache
swiftc -enable-bare-slash-regex -swift-version 5 -O -module-cache-path .build/cache Sources/*.swift -o "$app/Contents/MacOS/MathWaveStudio"
cp Info.plist "$app/Contents/"
cp -R Demos "$app/Contents/Resources/"
if test -f Icon.icns; then cp Icon.icns "$app/Contents/Resources/"; fi
cp -R Resources/. "$app/Contents/Resources/"
xattr -cr "$app"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if test -d "dist/MathWave Studio.app"; then mv "dist/MathWave Studio.app" ".build/previous-${stage##*/}.app"; fi
mv "$app" dist/
ln -sf 'MathWave Studio.app/Contents/MacOS/MathWaveStudio' dist/mathwave-cli
