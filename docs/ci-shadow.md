# GitHub Actions — Android Original + Shadow

Pushes to `master` and pull requests run analysis, tests and an Original debug build. Version tags build signed Original APKs for `arm64-v8a`, `armeabi-v7a` and `x86_64`, plus Shadow APKs for `arm64-v8a` and `x86_64`. The pinned sing-box and Xray releases lack Android ARM32 builds. Manual `workflow_dispatch` can skip Shadow.

## Public core sources

- sing-box and AmneziaWG: `Kaleert/nextlink-cores` release `cores-v1`. Both are validated with the corresponding JSON manifest (`SHA-256` and `size`).
- Xray: official pinned release `v26.10.31`, using the corresponding Android ZIP. Set `NEXTLINK_XRAY_SHA256` for ARM64 and `NEXTLINK_XRAY_X86_64_SHA256` for x86_64 to enforce the verified ZIP hashes.
- GeoIP/GeoSite: jsDelivr mirror of Loyalsoldier's `release` branch. These are **mutable** upstream rules. Pin/checksum them before claiming byte-for-byte reproducible releases.

CI does not require heavy core binaries committed to Git. It downloads them for Shadow and stages `dist/shadow/...`, which `scripts/build_releases.sh` consumes. The packaging verifier checks ELF headers, ABI and the APK layout. It does **not** test VPN connections on real Android hardware.

## Release signing

Configure these repository Actions secrets before tag or dispatch release runs:

- `ANDROID_KEYSTORE_BASE64`: `base64 -w0 android/upload-keystore.jks`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

**Never commit private keys, key.properties or secrets.** Preserve the signing key for upgrades. Existing debug-signed installs cannot be upgraded in place with a new signing key.

## Publishing

Make sure the `nextlink` repository has a first commit and workflow on `main`. Test the CI run. Version in `pubspec.yaml` must match the tag.

```sh
git tag 'v1.0.0-beta+4'
git push origin 'v1.0.0-beta+4'
```

GitHub Actions publishes `NextLink-<abi>.apk` for Original and `NextLink-<abi>-s.apk` for Shadow, each with a `.sha256` file. Tags with a prerelease suffix publish as GitHub prereleases.

Before public release, check installation on each supported ABI, core startup, LAN routing, VPN stop and updates from the previous signed version.
