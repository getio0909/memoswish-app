# Contributing to Memoswish App

Use an issue for a reproducible bug or a proposed change. Describe the affected app version, platform, server version, and expected behavior. Remove credentials and private data from examples. Report vulnerabilities using the process in [SECURITY.md](SECURITY.md).

Keep HTTP transport and platform integrations behind the existing client interfaces. For changes to wire types, use the JSON schemas and fixtures from the [server repository](https://github.com/getio0909/memoswish-server) and update the relevant contract tests here.

Run the format check, analyzer, and tests listed in the [README](README.md) before opening a pull request. Add focused tests for behavior changes and update both language catalogs for new interface text.

With JDK 21 and the Android SDK installed, run `flutter pub get`, then build both debug APKs from the repository root.

```sh
flutter build apk --debug --flavor community
flutter build apk --debug --flavor commercial
```

For the live tests, check out the server repository's `main` branch alongside this repository as `../memoswish-server`. From the app root, run the same commands used by the weekly and manually dispatched live job.

```sh
cargo +1.100.0 build --locked --manifest-path ../memoswish-server/server/Cargo.toml -p memoswishd
tool/live-e2e ../memoswish-server/server/target/debug/memoswishd
```

Follow the [code of conduct](CODE_OF_CONDUCT.md) in issues and reviews.

## Android releases

Configure four repository Actions secrets before tagging a signed release. `ANDROID_KEYSTORE_BASE64` holds the base64-encoded release keystore. `ANDROID_KEYSTORE_PASSWORD` opens it. `ANDROID_KEY_ALIAS` selects the signing key and `ANDROID_KEY_PASSWORD` unlocks that key. The workflow decodes the keystore into the runner's temporary directory for the signing step and removes it afterward. An incomplete secret set produces a notice and skips building and publishing.

Use the version in `pubspec.yaml` before the `+`, and increment its build number for a new Android upload. For version 1.0.0, tag the tested public commit with `git tag v1.0.0-rc.1` and push that tag with `git push origin v1.0.0-rc.1`. The suffix marks a GitHub pre-release and becomes part of the Android version name. A final release uses `v1.0.0`.

The release contains community and commercial APKs, the community AAB and `SHA256SUMS`. Download all four files into one directory. Run `gh attestation verify SHA256SUMS --repo getio0909/memoswish-app`, followed by `sha256sum -c SHA256SUMS`. To verify an individual package's provenance, pass its filename to the same `gh attestation verify` command.

The release also includes the Sigstore provenance bundle. To use the downloaded attestation, add `--bundle memoswish-<version>.sigstore.json` to the verification command.
