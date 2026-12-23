#!/bin/bash
set -eu
if [[ -f env.sh ]]; then source env.sh; fi
tools="$ANDROID_HOME/build-tools/36.0.0"
apk=build/app/outputs/flutter-apk/app-release.apk
"$tools/apksigner" verify --verbose --print-certs "$apk"
"$tools/zipalign" -c -P 16 4 "$apk"
"$tools/aapt" dump badging "$apk" > build/badging.txt
grep -E '^(package:|application-label:|sdkVersion|targetSdkVersion|native-code|uses-permission)' build/badging.txt
grep -q "name='ru.nz.landscape_todo'" build/badging.txt
grep -q 'arm64-v8a' build/badging.txt
grep -q "android.permission.INTERNET" build/badging.txt
unzip -tq "$apk"
mkdir -p outputs
cp "$apk" outputs/MyDay-0.2.0-arm64.apk
shasum -a 256 outputs/MyDay-0.2.0-arm64.apk
