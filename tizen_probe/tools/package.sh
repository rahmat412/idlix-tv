#!/bin/sh
# Builds a signed build/IdlixTvTest.wgt. Usage: tools/package.sh <certificate profile>
set -eu
cd "$(dirname "$0")/.."
profile=${1:?Usage: tools/package.sh <certificate profile name>}
command -v tizen >/dev/null || { echo "Samsung's 'tizen' command is not on the PATH. See README.md." >&2; exit 1; }
rm -rf build
mkdir -p build/app build/out
cp -R config.xml index.html icon.png js service build/app/
tizen package -t wgt -s "$profile" -o "$PWD/build/out" -- "$PWD/build/app"
mv build/out/*.wgt build/IdlixTvTest.wgt
echo "Built build/IdlixTvTest.wgt"
