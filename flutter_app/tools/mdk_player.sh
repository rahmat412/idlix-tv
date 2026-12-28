#!/bin/bash
# Adds the video player for Windows and Linux, which also boosts the sound on Apple
# devices. It is not in pubspec.yaml because it would also be built into the Android
# apps, at about 10 MB each.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter pub add 'mdk_player:{"path":"packages/mdk_player"}'
