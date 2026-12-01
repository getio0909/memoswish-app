# Contributing to Memoswish App

> **Read-only mirror:** `getio0909/memoswish-app` is a read-only mirror synced from the canonical repository [**getio0909/memoswish**](https://github.com/getio0909/memoswish). Do not open issues or pull requests in this repository—changes made directly here are overwritten on sync.

Submit all bug reports, feature requests, discussions of changes, and pull requests in the canonical repository:

- Issues: <https://github.com/getio0909/memoswish/issues>
- Pull requests and full contributor guide: <https://github.com/getio0909/memoswish/blob/main/CONTRIBUTING.md>
- Private security reports: [SECURITY.md](SECURITY.md) (<https://github.com/getio0909/memoswish/security/advisories/new>)

Follow the [Code of Conduct](CODE_OF_CONDUCT.md) in all issues and reviews. See [SUPPORT.md](SUPPORT.md) and [MAINTAINERS.md](MAINTAINERS.md) for maintenance scope.

## Local app checks (mirror checkout)

The commands below verify the app tree locally. Make actual code changes and open pull requests against [`getio0909/memoswish`](https://github.com/getio0909/memoswish), where server, app, and wire-contract changes are reviewed together.

- Keep HTTP transport and platform integrations behind the existing client interfaces, add focused tests for behavior changes, and update both language catalogs for new interface text.
- Run the format check, analyzer, unit tests, and bundle build listed in [README.md](README.md).
- With JDK 21 and the Android SDK installed, run `flutter pub get`, then build both debug APKs from the repository root:

```sh
flutter build apk --debug --flavor community
flutter build apk --debug --flavor commercial
```

- For live tests against a local server mirror checked out alongside this repository as `../memoswish-server`, run:

```sh
cargo +1.100.0 build --locked --manifest-path ../memoswish-server/server/Cargo.toml -p memoswishd
tool/live-e2e ../memoswish-server/server/target/debug/memoswishd
```

## Android releases and verification (maintainer reference)

GitHub Releases on `getio0909/memoswish-app` remain the download location for signed Android packages.

### Verifying a downloaded release

Download the community APK, `SHA256SUMS` and `memoswish-<version>.sigstore.json` from the release into one directory. For version 1.0.0, run the following commands.

```sh
gh attestation verify SHA256SUMS --bundle memoswish-1.0.0.sigstore.json --repo getio0909/memoswish-app
sha256sum -c SHA256SUMS
```

### Maintainer release workflow

Configure four repository Actions secrets. `ANDROID_KEYSTORE_BASE64` holds the base64-encoded release keystore, `ANDROID_KEYSTORE_PASSWORD` opens it, `ANDROID_KEY_ALIAS` selects the key and `ANDROID_KEY_PASSWORD` unlocks it. An incomplete set fails the build. The community APK must match the certificate fingerprint in `.github/release-signer.sha256`.

Dispatch **Android release** with `dry_run` enabled to build and verify the workflow artifacts. Download `android-release` for the release candidate and `android-profile` for device measurements.

Use the version before the `+` in `pubspec.yaml` for the tag and increment the build number for a new Android upload. Pushing `v1.0.0-rc.1`, for example, publishes a verified prerelease with Android version name `1.0.0-rc.1`. Pushing `v1.0.0` stages a draft. To publish it as latest, dispatch **Promote Android release** from the default branch with the exact final tag. Promotion downloads and verifies the staged files. A retry checks the existing assets and fails if the draft is incomplete.
