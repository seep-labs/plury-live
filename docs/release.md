# Publishing a version

1. Raise `version` in `pubspec.yaml`, also the number after the `+`. If a part of the engine changed, run
   `tool/collect_licenses.py`.
2. Run all tests, then `flutter build apk --release --target-platform android-arm64`.
3. Sign the file with the release key. The key and its password never go into this repository. An app signed with
   another key cannot update an installed one, so keep a backup of both.

   ```bash
   apksigner sign --ks <release key> --out plury-live-<version>.apk app-release.apk
   apksigner verify --print-certs plury-live-<version>.apk
   ```

4. Tag the commit that the file was built from `v<version>`, and attach the file with its SHA-256 to a GitHub release. The
   GPL asks for the source of exactly that version, which the tag gives.
