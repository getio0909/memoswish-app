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

The release contains community and commercial APKs, the community AAB, and `SHA256SUMS`. Download all four files into one directory. Run `gh attestation verify SHA256SUMS --repo getio0909/memoswish-app`, followed by `sha256sum -c SHA256SUMS`. To verify an individual package's provenance, pass its filename to the same `gh attestation verify` command.

The release also includes the Sigstore provenance bundle. To use the downloaded attestation, add `--bundle memoswish-<version>.sigstore.json` to the verification command.

### Maintainer release workflow

Configure four repository Actions secrets before tagging a signed release: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, and `ANDROID_KEY_PASSWORD`. The workflow decodes the keystore into the runner's temporary directory for the signing step and removes it afterward. An incomplete secret set produces a notice and skips building and publishing.

Use the version in `pubspec.yaml` before the `+`, and increment its build number for a new Android upload. Tag the tested public commit (for example `v1.0.0-rc.1` for a pre-release, or `v1.0.0` for a final release) and push the tag explicitly.
