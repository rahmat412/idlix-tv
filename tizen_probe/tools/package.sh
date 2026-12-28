#!/bin/sh
# Builds build/com.idlix.tizen.wgt.
# Usage: tools/package.sh [certificate profile]
# Without a profile the package is unsigned; it has to be signed before a TV takes it.
set -eu
cd "$(dirname "$0")/.."
wgt=$PWD/build/com.idlix.tizen.wgt
rm -rf build
mkdir -p build/app
cp -R config.xml index.html icon.png js service build/app/
if [ $# -eq 0 ]; then
  (cd build/app && zip -qrX "$wgt" .)
else
  command -v tizen >/dev/null || { echo "Samsung's 'tizen' command is not on the PATH. See README.md." >&2; exit 1; }
  mkdir build/out
  tizen package -t wgt -s "$1" -o "$PWD/build/out" -- "$PWD/build/app"
  mv build/out/*.wgt "$wgt"
fi
echo "Built $wgt"
