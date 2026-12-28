#!/bin/bash
# Builds the files for a release into flutter_app/dist:
#   com.idlix.mobile.apk     Android phones and tablets
#   com.idlix.tv.apk         Android TV
#   com.idlix.ios.ipa        iPhone and iPad, unsigned
#   com.idlix.macos.dmg      Mac, Apple Silicon and Intel
#   com.idlix.tizen.wgt      Samsung TV test app, unsigned
#   com.idlix.windows.zip    Windows (built on Windows)
#   com.idlix.linux.tar.gz   Linux (built on Linux)
# Usage: tools/release.sh [part...]   (no parts: everything this computer can build)
set -euo pipefail
cd "$(dirname "$0")/.."
out=$PWD/dist
mkdir -p "$out"

if [ $# -eq 0 ]; then
  case $(uname -s) in
    Darwin) set -- macos ios mobile tv tizen ;;
    Linux) set -- linux ;;
    *) set -- windows ;;
  esac
fi

# Builds with the extra video player, then takes it out again: the Android apps
# would grow by it too.
with_mdk_player() {
  local saved status=0
  saved=$(mktemp)
  # Flutter rewrites these when a plugin is added.
  tar -cf "$saved" pubspec.yaml pubspec.lock macos/Flutter/GeneratedPluginRegistrant.swift \
    linux/flutter/generated_plugin* windows/flutter/generated_plugin*
  tools/mdk_player.sh && "$@" || status=$?
  tar -xf "$saved"
  rm "$saved"
  flutter pub get >/dev/null
  return "$status"
}

macos() {
  with_mdk_player flutter build macos --release
  local app=build/macos/Build/Products/Release/IDLIX.app stage
  codesign --verify --deep --strict "$app"
  stage=$(mktemp -d)
  cp -R "$app" "$stage/"
  ln -s /Applications "$stage/Applications"
  hdiutil create -quiet -ov -volname IDLIX -srcfolder "$stage" -format ULFO \
    "$out/com.idlix.macos.dmg"
  rm -r "$stage"
}

ios() {
  with_mdk_player flutter build ios --release --no-codesign
  local stage
  stage=$(mktemp -d)
  mkdir "$stage/Payload"
  cp -R build/ios/iphoneos/Runner.app "$stage/Payload/"
  # An unsigned build keeps its debug information, which names this computer's folders.
  xcrun strip -Sx "$stage/Payload/Runner.app/Runner"
  rm -f "$out/com.idlix.ios.ipa"
  (cd "$stage" && zip -qry "$out/com.idlix.ios.ipa" Payload)
  rm -r "$stage"
}

apk() {
  # Phones and TVs are all ARM; leaving out Intel makes a smaller file.
  flutter build apk --release --flavor "$1" --target-platform android-arm,android-arm64
  cp "build/app/outputs/flutter-apk/app-$1-release.apk" "$out/com.idlix.$1.apk"
  grep -qs '^storeFile' ../local.properties ||
    echo "Note: no release key in ../local.properties, so $1 has a debug signature." >&2
}

tizen() {
  ../tizen_probe/tools/package.sh
  cp ../tizen_probe/build/com.idlix.tizen.wgt "$out/"
}

windows() {
  tools/mdk_player.sh
  flutter build windows --release
  local app=build/windows/x64/runner/Release dll
  # Not every PC has the C++ runtime.
  for dll in msvcp140 vcruntime140 vcruntime140_1; do
    cp "/c/Windows/System32/$dll.dll" "$app/"
  done
  rm -f "$out/com.idlix.windows.zip"
  (cd "$app" && 7z a -bso0 "$(cygpath -w "$out/com.idlix.windows.zip")" .)
}

linux() {
  tools/mdk_player.sh
  flutter build linux --release
  tar -C build/linux/x64/release --transform 's/^bundle/idlix/' \
    -czf "$out/com.idlix.linux.tar.gz" bundle
}

for part in "$@"; do
  case $part in
    macos | ios | tizen | windows | linux) "$part" ;;
    mobile | tv) apk "$part" ;;
    *) echo "Unknown part: $part" >&2; exit 1 ;;
  esac
done
ls -lh "$out"
