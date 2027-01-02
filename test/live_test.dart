// SPDX-License-Identifier: GPL-3.0-or-later
//
// The whole way from sound to translated text, with the real engine and real models. It downloads about 100 MB the
// first time, so it runs only when asked: PLURY_LIVE_MODELS=<folder to keep the models in> flutter test
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:plury_live/catalog.dart';
import 'package:plury_live/engine/live_engine.dart';
import 'package:plury_live/live_controller.dart';
import 'package:plury_live/model_store.dart';
import 'package:plury_live/transcript.dart';

class Recording implements SoundSource {
  Recording(File wav) : _pcm = wav.readAsBytesSync().sublist(44);

  final Uint8List _pcm;
  final ended = Completer<void>();

  @override
  Future<Stream<Uint8List>?> start() async {
    // Pieces of an odd length, as a phone may deliver them.
    Stream<Uint8List> pieces() async* {
      for (var i = 0; i < _pcm.length; i += 1777) {
        yield Uint8List.sublistView(_pcm, i, (i + 1777).clamp(0, _pcm.length));
      }
      ended.complete();
    }

    return pieces();
  }

  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

void main() {
  final folder = Platform.environment['PLURY_LIVE_MODELS'];
  final catalog = Catalog.parse(File('assets/catalog.json').readAsStringSync());

  test('a missing model is an error, not a crash', () async {
    await expectLater(
      SpeechRecognizer.start(model: '/nowhere', vad: '/nowhere', language: 'en'),
      throwsA(isA<EngineException>()),
    );
    await expectLater(
      TextTranslator.start([
        const TranslatorFiles(model: '/no.bin', sourceVocab: '/no.spm', targetVocab: '/no.spm', shortlist: '/no.bin'),
      ]),
      throwsA(isA<EngineException>()),
    );
    await expectLater(
      TextTranslator.startTinyTranslate(
        core: '/no.ttpack',
        srcLang: '/no.ttpack',
        srcIn: '/no.ttpack',
        tgtLang: '/no.ttpack',
        tgtOut: '/no.ttpack',
      ),
      throwsA(isA<EngineException>()),
    );
  });

  for (final (to, expected) in [('de', 'Land'), ('fa', 'کشور')]) {
    test(
      'English speech becomes text in $to',
      () async {
        final store = ModelStore(Directory(folder!));
        final pair = LanguagePair(catalog.language('en')!, catalog.language(to)!);
        await store.download(catalog.packsFor(pair, engine: TranslationEngine.mozilla));

        final recording = Recording(File('test/data/jfk.wav'));
        final live = LiveController(
          catalog: catalog,
          store: store,
          pair: pair,
          engine: TranslationEngine.mozilla,
          sound: recording,
          keepScreenOn: (_) async {},
        );
        final seen = <Sentence, String>{};
        live.addListener(() {
          for (final s in live.transcript.sentences) {
            if (s.translation case final translation?) {
              final first = seen.putIfAbsent(s, () => translation);
              expect(translation, first, reason: 'a sentence’s translation must never change once set');
            }
          }
        });
        final time = Stopwatch()..start();
        await live.start();
        await recording.ended.future;
        await live.stop();
        time.stop();

        expect(live.error, isNull);
        expect(live.state, LiveState.idle);
        final heard = live.transcript.sentences.map((s) => s.text).join(' ');
        expect(heard.toLowerCase(), contains('what you can do for your country'));
        expect(live.transcript.sentences.map((s) => s.translation), everyElement(isNotEmpty));
        expect(live.translatedText, contains(expected));
        expect(seen.length, live.transcript.sentences.length);
        printOnFailure(live.translatedText);
        // ignore: avoid_print
        print('11 s of sound in ${time.elapsedMilliseconds} ms\n${live.translatedText}');
        live.dispose();
        store.dispose();
      },
      skip: folder == null ? 'set PLURY_LIVE_MODELS to run it' : false,
      timeout: const Timeout(Duration(minutes: 5)),
    );
  }
}
