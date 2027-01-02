// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plury_live/catalog.dart';

void main() {
  final catalog = Catalog.parse(File('assets/catalog.json').readAsStringSync());
  LanguagePair pair(String from, String to) => LanguagePair(catalog.language(from)!, catalog.language(to)!);

  test(
    'needs one translation model to or from English, two otherwise for Mozilla, and modular packs for TinyTranslate',
    () {
      List<String> mozillaPacks(String from, String to) => [
        for (final p in catalog.packsFor(pair(from, to), engine: TranslationEngine.mozilla)) p.id,
      ];
      expect(mozillaPacks('fa', 'en'), ['vad', 'speech/fa', 'translation/fa-en']);
      expect(mozillaPacks('en', 'de'), ['vad', 'speech/en-es-it-pt', 'translation/en-de']);
      expect(mozillaPacks('fa', 'de'), ['vad', 'speech/fa', 'translation/fa-en', 'translation/en-de']);

      List<String> tinyPacks(String from, String to) => [for (final p in catalog.packsFor(pair(from, to))) p.id];
      expect(tinyPacks('fa', 'de'), ['vad', 'speech/fa', 'tinytranslate/core', 'tinytranslate/fa', 'tinytranslate/de']);
      // Languages without a TinyTranslate pack fall back to Mozilla.
      expect(tinyPacks('en', 'eu'), ['vad', 'speech/en-es-it-pt', 'translation/en-eu']);
    },
  );

  test('offers a language only where a model exists', () {
    final azerbaijani = catalog.language('az')!; // no released model into English
    expect(azerbaijani.canBeSpoken, isFalse);
    expect(azerbaijani.canBeRead, isTrue);
    expect(catalog.language('ca')!.canBeSpoken, isFalse); // no speech model
    expect(catalog.languages.where((l) => l.canBeSpoken).length, greaterThan(45));
  });

  test('every file has what a safe download needs', () {
    for (final pack in catalog.packs.values) {
      expect(pack.files, isNotEmpty);
      for (final file in pack.files) {
        expect(file.url.scheme, 'https');
        expect(file.sha256, matches(RegExp(r'^[0-9a-f]{64}$')));
        expect(file.size, greaterThan(1000));
      }
      if (pack.id.startsWith('translation/')) {
        expect(pack.file('model'), isNotNull, reason: pack.id);
        expect(pack.file('lexicalShortlist'), isNotNull, reason: pack.id);
        expect(pack.file('vocab') ?? pack.file('srcVocab'), isNotNull, reason: pack.id);
        expect(pack.file('vocab') ?? pack.file('trgVocab'), isNotNull, reason: pack.id);
      }
    }
  });

  test('describes shared models by all their languages', () {
    expect(catalog.describe(catalog.packs['speech/fr-de']!), 'Speech: French, German');
    expect(catalog.describe(catalog.packs['translation/en-fa']!), 'English to Persian');
    expect(catalog.describe(catalog.packs['translation/hbs-en']!), 'Bosnian, Croatian, Serbian to English');
    expect(catalog.describe(catalog.tinyTranslateCore), 'TinyTranslate core');
    expect(catalog.describe(catalog.packs['tinytranslate/fa']!), 'TinyTranslate: Persian');
  });
}
