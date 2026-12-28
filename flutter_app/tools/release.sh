#!/bin/sh
# Builds every file for a release into flutter_app/dist:
#   com.idlix.mobile.apk  Android phones
#   com.idlix.tv.apk      Android TV
#   com.idlix.macos.dmg   Mac, Apple Silicon and Intel
# Usage: tools/release.sh [macos] [mobile] [tv]   (no names: all three)
set -eu
cd "$(dirname "$0")/.."
out=dist
mkdir -p "$out"
[ $# -gt 0 ] || set -- macos mobile tv

mac() {
  flutter build macos --release
  app=build/macos/Build/Products/Release/IDLIX.app
  codesign --verify --deep --strict "$app"
  stage=$(mktemp -d)
  cp -R "$app" "$stage/"
  ln -s /Applications "$stage/Applications"
  hdiutil create -quiet -ov -volname IDLIX -srcfolder "$stage" -format ULFO \
    "$out/com.idlix.macos.dmg"
  rm -r "$stage"
}

apk() {
  # Phones and TVs are all ARM; leaving out Intel makes a smaller file.
  flutter build apk --release --flavor "$1" --target-platform android-arm,android-arm64
  cp "build/app/outputs/flutter-apk/app-$1-release.apk" "$out/com.idlix.$1.apk"
}

for part in "$@"; do
  case $part in
    macos) mac ;;
    mobile | tv) apk "$part" ;;
    *) echo "Unknown part: $part" >&2; exit 1 ;;
  esac
done

grep -qs '^storeFile' ../local.properties ||
  echo "Note: no release key in ../local.properties, so the APKs have a debug signature." >&2
cd "$out"
shasum -a 256 com.idlix.* > SHA256SUMS.txt
ls -lh
