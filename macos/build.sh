#!/bin/bash
set -eo pipefail
cd "$(dirname "$0")/.."
if [[ -f env.sh ]]; then source env.sh; fi
out=build/mac
app="outputs/Мой день.app"
contents="$app/Contents"
mkdir -p "$out" "$contents"/{Frameworks,MacOS,Resources}
if [[ "$1" != --package-only ]]; then
  flutter assemble --output="$out" -dTargetPlatform=darwin -dDarwinArchs=arm64 -dBuildMode=release -dTargetFile=lib/main.dart -dTreeShakeIcons=false release_macos_bundle_flutter_assets
fi
plugin=$(python3 -c 'import json;print(next(p["path"] for p in json.load(open(".flutter-plugins-dependencies"))["plugins"]["macos"] if p["name"]=="sqflite_darwin"))')/darwin/sqflite_darwin/Sources/sqflite_darwin
clang -include Foundation/Foundation.h -arch arm64 -mmacosx-version-min=13.0 -O2 -fobjc-arc -fmodules -fmodules-cache-path="$PWD/build/clang" -F"$out" -framework FlutterMacOS -framework Cocoa -lsqlite3 -I"$plugin/include" -I"$plugin/include/sqflite_darwin" -Wl,-rpath,@executable_path/../Frameworks macos/main.m "$plugin"/*.m -o "$contents/MacOS/MyDay"
cp macos/Info.plist "$contents/"
cp macos/Day.icns "$contents/Resources/"
for f in App FlutterMacOS; do
  target="$contents/Frameworks/$f.framework"
  ditto --norsrc "$out/$f.framework" "$target"
  codesign --force --sign - "$target"
done
codesign --force --sign - "$app"
codesign --verify --deep --strict --verbose=2 "$app"
