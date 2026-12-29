# Plan

## Order of work

1. **Android app** (in progress). The app chooses languages, downloads models and translates live. What is left:
   - [ ] Measure speed on real phones, including a cheap one
   - [ ] Use the phone's fast cores (`tinyasr.h` explains how)
   - [ ] Persian and German screens
   - [ ] Signing key and Google Play listing
2. **iPhone app** from the same code: the engine's build for iOS in `hook/build.dart`, then the same tests on phones.
3. **Release** on Google Play and the App Store. This repository must be public before that.

## Decisions

- **One app in Flutter** for Android and iPhone, instead of one in Kotlin and one in Swift. The screens are few, and all
  the hard work is in the native engine, which Dart calls directly.
- **The translation engine is compiled into the app.** Mozilla's copy of Bergamot supports ARM processors, so neither
  platform needs WebAssembly. That settles the question of iPhones, which do not let an app compile WebAssembly.
- **Two boxes on the live screen.** The translation is in a large box and the original in a smaller one below, so that a
  reader can follow one language without the other in between.
- **Text only.** Reading translations aloud was tried on a Mac. Pausing the microphone while the voice talked cut
  sentences in pieces and made the translation worse.
- **Models are downloaded, not bundled.** A speech model is about 30 to 40 MB, a translation model about 15 to 40 MB per
  direction. Every download is checked against the SHA-256 in `assets/catalog.json`.
- **Translation goes through English.** Between two other languages it takes two models and is less accurate.
- **52 languages can be spoken and 58 read** (December 2026). A language is offered only where Mozilla has a released
  model for that direction. TinyASR's other languages could be offered as transcription only.
- **Digits:** the Persian model misread Persian digits, so they are converted to 0-9 before translation.
- **Android 9 or newer, on 64-bit ARM** for now. The translation engine needs both; older phones need more work in it.

## Before the first release

- [x] Agreement from TinyASR's author to distribution through the app stores, as long as the app is open source, and to
      serving the models ourselves ([answer](https://github.com/dkaraush/tinyasr/issues/60#issuecomment-8165953296))
- [x] Licence of the Firefox Translations models: MPL-2.0, says
      [Mozilla](https://github.com/mozilla/translations#readme)
- [ ] Where the models are hosted: our own copy or the original servers. Test versions use the original ones: GitHub for
      speech and Mozilla's storage for translation.
- [ ] Trademark search for the name
- [ ] Privacy policy
