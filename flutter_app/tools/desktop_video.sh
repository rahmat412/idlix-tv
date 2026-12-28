#!/bin/bash
# Adds the video player for Windows and Linux. It is not in pubspec.yaml because it
# would also be built into the phone, TV and Mac apps, at about 10 MB each.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter pub add 'desktop_video:{"path":"packages/desktop_video"}'
