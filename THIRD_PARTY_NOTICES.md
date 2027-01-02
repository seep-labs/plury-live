# Third-party notices

The app contains or downloads these components. `tool/fetch_engine.sh` pins the versions of the translation engine, and
`assets/catalog.json` those of the models. Flutter packages are listed in `pubspec.lock`. The full licences of everything
in the engine are in `assets/engine_licenses.txt`, and the app shows them on its About page.

| Component | Used for | Licence | Upstream |
| --- | --- | --- | --- |
| TinyASR, code and models, at `39021c5` | Speech recognition | GPL-3.0-or-later | <https://github.com/dkaraush/tinyasr> |
| TinyTranslate, code and models, at `7a5531c` | Translation engine and models | Apache-2.0 | <https://github.com/dkaraush/tinytranslate> |
| YODAS v3 (training data of the TinyASR models) | Attribution | CC BY 3.0 | <https://huggingface.co/datasets/espnet/yodas3> |
| Silero VAD | Finding speech | MIT | <https://github.com/snakers4/silero-vad> |
| Bergamot Translator, Mozilla's version | Translation engine | MPL-2.0 | <https://github.com/mozilla/translations> |
| Marian | Part of Bergamot | MIT | <https://github.com/marian-nmt/marian-dev> |
| SentencePiece, ruy | Parts of Bergamot | Apache-2.0 | <https://github.com/google/sentencepiece>, <https://github.com/google/ruy> |
| simd_utils | Part of Bergamot | BSD-2-Clause | <https://github.com/JishinMaster/simd_utils> |
| ssplit-cpp | Sentence splitting, part of Bergamot | Apache-2.0 | <https://github.com/browsermt/ssplit-cpp> |
| PCRE2 | Used by ssplit-cpp | BSD-3-Clause | <https://github.com/PCRE2Project/pcre2> |
| Firefox Translations models | Translation | MPL-2.0 | <https://github.com/mozilla/translations> |
