# IDLIX (Flutter)

The IDLIX app for every platform, built from one codebase:

| Flavor / platform | Application ID     | Interface                   |
|-------------------|--------------------|-----------------------------|
| `mobile`          | `com.idlix.mobile` | touch                       |
| `tv`              | `com.idlix.tv`     | remote control / TV         |
| macOS             | `com.idlix.macos`  | touch, mouse and keyboard   |
| Windows, Linux    | `com.idlix.linux`  | touch, mouse and keyboard   |
| iOS               | `com.idlix.idlix`  | touch                       |

Android debug builds add `.debug` to the ID.

## Commands

```bash
flutter pub get
dart analyze
flutter test

flutter run --flavor mobile
flutter run --flavor tv

flutter run -d macos

tools/release.sh            # every file this computer can build, into dist/
tools/release.sh macos tv   # only some of them

flutter test integration_test -d macos   # the real player and security check
```

Windows and Linux are built and tried by `.github/workflows/desktop.yml`; the files are
under "Artifacts" of each run. To build them yourself, run `tools/mdk_player.sh` first. It
adds their video player (`fvp`) to `pubspec.yaml`, which is not committed because it would add
about 10 MB to the Android apps. The iPhone and Mac apps use that player only while the volume
is boosted; without the script they do not offer the boost. `tools/release.sh` adds it by itself.

Only Android has flavors; the others run the mobile interface, or the TV one with
`--dart-define=APP_FORM=tv` (handy for trying it without a TV).

## Build settings

Pass these with `--dart-define=NAME=value`; defaults are in `lib/core/config.dart`.

| Name               | Meaning                                    |
|--------------------|--------------------------------------------|
| `BACKEND_BASE_URL` | Backend host. Sign-in goes to this host.   |
| `SUBDL_API_KEY`    | Built-in SubDL key                         |
| `RELEASES_INI_URL` | Where the in-app updater looks (Android)   |
| `APP_FORM`         | `mobile` or `tv`, overrides the flavor     |

Release signing reads `storeFile`, `storePassword`, `keyAlias` and `keyPassword`
from `local.properties` in the repository root. Without them the APK is signed with
the debug key and must not be published.

## Layout

```
lib/
  core/       models, repositories, stores, DNS over HTTPS, HLS proxy, updater
  playback/   what to play (PlaybackSession) and the player itself (PlayerEngine)
  downloads/  offline downloads
  features/   screen logic shared by both interfaces
  ui/         widgets shared by both interfaces
  mobile/     touch screens
  tv/         remote-control screens
  platform/   bridge to native Android code (PiP, media session, installer, ...) and
              what the Windows web view needs
```

Playback goes through a small proxy on the device (`core/hls/hls_proxy.dart`). It
carries the stream's token on to every playlist and segment, applies the DNS
setting, picks the quality, and serves downloaded files.

A video address stops working after an hour. `PlayerEngine` gets a new one after 50 minutes
and the proxy swaps it in, so the video goes on.
