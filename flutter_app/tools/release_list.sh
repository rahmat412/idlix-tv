#!/bin/bash
# Writes releases.ini, where the apps look for a newer version. It goes into the
# release together with the files.
# Usage: tools/release_list.sh <folder with com.idlix.*> <tag>
set -euo pipefail
folder=$(cd "$1" && pwd)
base=https://github.com/rahmat412/idlix-tv/releases/download/$2
cd "$(dirname "$0")/.."
version=$(sed -n 's/^version: \([0-9.]*\)+.*/\1/p' pubspec.yaml)
tv=$(sed -n '/create("tv")/,/}/s/.*versionName = "\(.*\)"/\1/p' android/app/build.gradle.kts)
[ -n "$version" ] && [ -n "$tv" ]

while read -r section file number; do
  sum=$(shasum -a 256 "$folder/$file" | cut -d' ' -f1)
  printf '[%s]\nversion=%s\nlink=%s\nsha256=%s\n\n' "$section" "$number" "$base/$file" "$sum"
done > "$folder/releases.ini" <<EOF
TV com.idlix.tv.apk $tv
Mobile com.idlix.mobile.apk $version
iOS com.idlix.ios.ipa $version
macOS com.idlix.macos.dmg $version
Windows com.idlix.windows.zip $version
Linux com.idlix.linux.tar.gz $version
EOF
