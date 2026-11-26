[简体中文](README.zh-CN.md)

# Memoswish App

[![CI](https://github.com/getio0909/memoswish-app/actions/workflows/mobile.yml/badge.svg)](https://github.com/getio0909/memoswish-app/actions/workflows/mobile.yml) [![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

Website and docs: <https://getio0909.github.io/memoswish-website/>

The Flutter client for Memoswish (忆刷), a swipe-based microlearning app.

The project is in pre-1.0 development. You swipe through a full-screen review feed, flip cards, and save material for later. Cards can show rich content and, when the server supplies timings, highlight words in sync with speech. The app supports background audio ducking and prefetches assets for upcoming cards.

## Requirements

Use Flutter 3.47.9 with Dart 3.13.7. On Linux, tests and builds with native assets require a C/C++ toolchain. Running the desktop app also requires the [Flutter Linux build prerequisites](https://docs.flutter.dev/platform-integration/linux/setup), the libsecret development headers, and a graphical session. Android and Apple builds require the SDK for the target platform.

## Quick start

Start a local [Memoswish server](https://github.com/getio0909/memoswish-server) with its default SQLite and demo configuration. Then, from this repository’s root, fetch dependencies and start the app on a Linux desktop.

```sh
flutter pub get
flutter run -d linux
```

On the same machine, connect to `http://127.0.0.1:8787`. The Android emulator uses its host-loopback address. On a physical device, enter a server URL the device can reach. If the server uses multi-tenant mode, sign in.

## Configuration

The connection screen accepts a self-hosted server URL. To set a build-time default, pass [config.example.json](config.example.json) to Flutter with `--dart-define-from-file`, and adjust `MEMOSWISH_SERVER_URL` for your device. Setting `MEMOSWISH_CLOUD_URL` enables the hosted connection option. Keep credentials out of build-time settings. Android and iOS builds select the `community` or `commercial` flavor.

## Build and test

After fetching dependencies, run these commands from the repository root.

```sh
dart format --output=none --set-exit-if-changed lib test e2e
flutter analyze
flutter test
flutter build bundle
```

The last command compiles the Flutter asset bundle. Live tests are in `e2e/`. The `tool/live-e2e` script takes the path to a built `memoswishd` from the server repository and uses curl to check readiness.

## Layout

- `lib/` contains application code, UI, localization, and the public Flutter entry point.
- `android/`, `ios/`, `linux/`, `macos/`, and `windows/` contain platform runners.
- `test/`, `protocol/`, and `compatibility/` contain tests and their wire fixtures.
- `brand/`, `assets/brand/`, and `tool/` contain brand inputs and development tools.

## Contributing and security

Read [CONTRIBUTING.md](CONTRIBUTING.md) and the [code of conduct](CODE_OF_CONDUCT.md). Report vulnerabilities privately as described in [SECURITY.md](SECURITY.md).

## License

[Apache-2.0](LICENSE). See [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) for dependency notices. Brand artwork in this repository is under the same license. The license does not grant permission to use the Memoswish name or logo as a trademark (section 6).
