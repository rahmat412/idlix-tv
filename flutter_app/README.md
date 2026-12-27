# IDLIX (Flutter)

Flutter port of the two native Android apps in this repository, built from one
codebase:

| Flavor   | Replaces      | Application ID      | Interface            |
|----------|---------------|---------------------|----------------------|
| `mobile` | `:app-mobile` | `com.idlix.mobile` | touch                |
| `tv`     | `:app-tv`     | `com.idlix.tv`     | remote control / TV  |

Debug builds add `.debug` to the ID.

## Commands

```bash
flutter pub get
dart analyze
flutter test

flutter run --flavor mobile
flutter run --flavor tv

flutter build apk --release --flavor mobile --split-per-abi
flutter build apk --release --flavor tv --split-per-abi
```

iOS has no flavors; it runs the mobile interface, or the TV one with
`--dart-define=APP_FORM=tv` (handy for trying it without a TV).

## Build settings

Pass these with `--dart-define=NAME=value`; defaults are in `lib/core/config.dart`.

| Name               | Meaning                                    |
|--------------------|--------------------------------------------|
| `BACKEND_BASE_URL` | Backend host. Sign-in goes to this host.   |
| `SUBDL_API_KEY`    | Built-in SubDL key                         |
| `RELEASES_INI_URL` | Where the in-app updater looks (Android)   |
| `APP_FORM`         | `mobile` or `tv`, overrides the flavor     |

Release signing uses the same properties as the native apps, from
`local.properties` in the repository root (`storeFile`, `storePassword`,
`keyAlias`, `keyPassword`). Without them the APK is signed with the debug key and
must not be published.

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
  platform/   bridge to native Android code (PiP, media session, installer, ...)
```

Playback goes through a small proxy on the device (`core/hls/hls_proxy.dart`). It
carries the stream's token on to every playlist and segment, applies the DNS
setting, picks the quality, and serves downloaded files.
