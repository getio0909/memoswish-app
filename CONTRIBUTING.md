# Contributing to Memoswish App

> **Read-only mirror:** `getio0909/memoswish-app` is a read-only component mirror. Do not open issues or pull requests in this repository—changes made directly here are overwritten on sync.

Submit all bug reports, feature requests, and discussions of changes in the canonical public repository. Until the single public-upstream cutover, all code changes land through the single writable upstream and are synced out—do not open direct pull requests on the public code repositories before cutover (website-only pull requests are welcome on [`getio0909/memoswish-website`](https://github.com/getio0909/memoswish-website)):

- Issues: <https://github.com/getio0909/memoswish/issues>
- Discussions: <https://github.com/getio0909/memoswish/discussions>
- Full contributor guide (including Apache-2.0 licensing and voluntary DCO): <https://github.com/getio0909/memoswish/blob/main/CONTRIBUTING.md>
- Private security reports: [SECURITY.md](SECURITY.md) (<https://github.com/getio0909/memoswish/security/advisories/new>)

Follow the [Code of Conduct](CODE_OF_CONDUCT.md) in all issues and discussions. See [SUPPORT.md](SUPPORT.md) and [MAINTAINERS.md](MAINTAINERS.md) for maintenance scope (single-maintainer best-effort support for the latest `1.x` release).

## Local app checks (mirror checkout)

The commands below verify the app tree locally. Until the single public-upstream cutover, propose changes through issues or discussions in [`getio0909/memoswish`](https://github.com/getio0909/memoswish); direct public pull requests open on `getio0909/memoswish` after cutover, where server, app, and wire-contract changes are reviewed together.

- Keep HTTP transport and platform integrations behind the existing client interfaces, add focused tests for behavior changes, and update both language catalogs for new interface text.
- Run the format check, analyzer, unit tests, and bundle build listed in [README.md](README.md).
- With JDK 21 and the Android SDK installed, run `flutter pub get`, then build the debug and profile APKs for `com.memoswish.app` from the repository root.

```sh
flutter build apk --debug --flavor community
flutter build apk --profile --flavor community
```

- For live tests against a local server mirror checked out alongside this repository as `../memoswish-server`, run:

```sh
cargo +1.100.0 build --locked --manifest-path ../memoswish-server/server/Cargo.toml -p memoswishd
tool/live-e2e ../memoswish-server/server/target/debug/memoswishd
```

## Android releases and verification (maintainer reference)

There is no public release on `getio0909/memoswish-app` yet. After qualification and promotion, the final `1.0.1` single signed Android APK (`com.memoswish.app`, Tier 1, qualification pending; no Google Play, F-Droid, or App Store distribution) will be published under GitHub Releases here.

### Verifying a downloaded release

Download exactly the community APK, `SHA256SUMS` and `memoswish-<version>.sigstore.json` into one directory. The APK includes `assets/memoswish-release/LICENSE`, `assets/memoswish-release/THIRD_PARTY_NOTICES.txt` and the Flutter notices. For version 1.0.1, run the following commands.

```sh
gh attestation verify SHA256SUMS --bundle memoswish-1.0.1.sigstore.json --repo getio0909/memoswish-app
sha256sum -c SHA256SUMS
```

### Maintainer release workflow

Configure four repository Actions secrets. `ANDROID_KEYSTORE_BASE64` holds the base64-encoded release keystore, `ANDROID_KEYSTORE_PASSWORD` opens it, `ANDROID_KEY_ALIAS` selects the key and `ANDROID_KEY_PASSWORD` unlocks it. An incomplete set fails the build. The community APK must match the certificate fingerprint in `.github/release-signer.sha256`.

Dispatch **Android release** with `dry_run` enabled to build and verify the workflow artifacts. Download `android-release` for the release candidate and `android-profile` for device measurements.

Create 1.0 tags from the protected `release/1.0` branch. Use the version before the `+` in `pubspec.yaml` for the tag and increment the build number for a new Android upload. An RC tag such as `v1.0.1-rc.1` stages a verified draft. The final tag stages its own draft. To publish it, dispatch **Promote Android release** from the default branch with the final tag, approved release ID and SHA-256 of the original **android-release-snapshot** artifact's JSON file. Promotion verifies the approved snapshot, downloaded bytes and exact APK signer. A retry checks the original approval for drift.
