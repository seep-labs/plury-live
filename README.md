# Plury Live

Live translation on your phone, offline. Speak, and read each sentence in another language as soon as you finish it.

> **Status: early version.** The Android app is on the [releases page](https://github.com/seep-labs/plury-live/releases)
> and not in any store yet. It needs Android 9 or newer on a 64-bit phone. The iPhone app comes next. See the
> [plan](docs/plan.md).

## How it works

1. Choose the language you speak and the language you want to read.
2. The app shows the size of the models it needs, then downloads and checks them.
3. From then on it works without a connection. You can add or delete languages at any time.

Speech and translations are processed on the phone. The app needs the internet only to download models and to send
feedback, if you write some.

## Built on

- [TinyASR](https://github.com/dkaraush/tinyasr) for speech recognition
- [TinyTranslate](https://github.com/dkaraush/tinytranslate) for direct offline translation
- [Firefox Translations](https://github.com/mozilla/translations) models and the
  [Bergamot](https://github.com/browsermt/bergamot-translator) engine as an alternative translation option
- [Silero VAD](https://github.com/snakers4/silero-vad) to find speech in the sound

Their licences are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Building

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 with the Android SDK and NDK,
[Rust](https://rustup.rs), CMake and Ninja, on Linux or a Mac. The first build takes several minutes.

```bash
rustup target add aarch64-linux-android
tool/fetch_engine.sh
flutter build apk --release --target-platform android-arm64
```

The app is then at `build/app/outputs/flutter-apk/app-release.apk`. It needs Android 9 or newer. To run it on a
connected phone, use `flutter run --release`.

Tests run on 64-bit Linux, which also needs `libopenblas-dev`:

```bash
flutter test
PLURY_LIVE_MODELS=~/plury-live-models flutter test   # also from sound to translation, with real models
```

| Folder | What is in it |
| --- | --- |
| `lib/` | The app |
| `native/`, `hook/` | The C interface to the translation engine, and the build of both engines |
| `third_party/tinyasr/` | TinyASR's source, unchanged, without its models |
| `assets/catalog.json` | Languages and models, written by `tool/build_catalog.py` |

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## Licence

Copyright (C) 2026 The Plury Live authors.

Plury Live is free software under the [GNU General Public License](LICENSE), version 3 or (at your option) any later
version, with an [additional permission for app stores](LICENSE-APP-STORE-EXCEPTION.md).

The licence covers the code, not the names or logos "Plury", "Plury Live" and "Seep Labs". If you publish a changed
version, please give it a different name and icon.
