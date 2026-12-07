#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
stage=$(mktemp -d /private/tmp/mathwave-dmg.XXXXXX)
mkdir "$stage/install"
ditto --noextattr 'dist/MathWave Studio.app' "$stage/install/MathWave Studio.app"
xattr -cr "$stage/install/MathWave Studio.app"
codesign --verify --strict "$stage/install/MathWave Studio.app"
ln -s /Applications "$stage/install/Applications"
hdiutil create -quiet -volname 'MathWave Studio' -srcfolder "$stage/install" -format UDZO "$stage/MathWave Studio.dmg"
hdiutil verify "$stage/MathWave Studio.dmg"
mv "$stage/MathWave Studio.dmg" dist/
