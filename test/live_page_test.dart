// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plury_live/catalog.dart';
import 'package:plury_live/engine/live_engine.dart';
import 'package:plury_live/feedback.dart';
import 'package:plury_live/live_controller.dart';
import 'package:plury_live/model_store.dart';
import 'package:plury_live/transcript.dart';
import 'package:plury_live/ui/live_page.dart';
import 'package:plury_live/ui/text_box.dart';
import 'package:plury_live/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Silence implements SoundSource {
  @override
  Future<Stream<Uint8List>?> start() async => const Stream.empty();
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

class _StepSound implements SoundSource {
  final _controller = StreamController<Uint8List>();

  /// One 100 ms step of 16 kHz, 16-bit mono sound.
  static final step = Uint8List(3200);

  void sendStep() => _controller.add(step);

  @override
  Future<Stream<Uint8List>?> start() async => _controller.stream;

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() => _controller.close();
}

class _FakeRecognizer implements SpeechRecognizer {
  final Queue<List<dynamic>> replies = Queue();
  List<dynamic> finishReply = const [];

  @override
  Future<List<dynamic>> push(Uint8List pcm16) async => replies.isEmpty ? const [] : replies.removeFirst();

  @override
  Future<List<dynamic>> finish() async => finishReply;

  @override
  Future<void> close() async {}
}

class _FakeTranslator implements TextTranslator {
  final List<String> translated = [];

  @override
  Future<String> translate(String text) async {
    translated.add(text);
    return 'T:$text';
  }

  @override
  Future<void> close() async {}
}

/// Listens at once, without models.
class _Live extends LiveController {
  _Live({required super.catalog, required super.store, required super.pair}) : super(sound: _Silence());

  @override
  Future<void> start() async => state = LiveState.listening;

  @override
  Future<void> stop() async => state = LiveState.idle;

  void say(String text, String translation) {
    transcript.sentences.add(Sentence(text)..translation = translation);
    notifyListeners();
  }

  void speak(List<dynamic> events) {
    transcript.add(events);
    notifyListeners();
  }
}

void main() {
  final catalog = Catalog.parse(File('assets/catalog.json').readAsStringSync());

  Future<_Live> open(
    WidgetTester tester, {
    Size size = const Size(412, 915),
    String spoken = 'fa',
    String read = 'en',
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final live = _Live(
      catalog: catalog,
      store: ModelStore(Directory('none')),
      pair: LanguagePair(catalog.language(spoken)!, catalog.language(read)!),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: pluryTheme(Brightness.light),
        home: LivePage(
          controller: live,
          feedback: FeedbackOutbox(File('none'), appVersion: '1.2.3 (4)'),
          preferences: await SharedPreferences.getInstance(),
        ),
      ),
    );
    return live;
  }

  /// Returns the opaque prefix of a [Text] (or [Text.rich]) widget.
  String visibleText(WidgetTester tester, Finder finder) {
    final widget = tester.widget<Text>(finder);
    if (widget.data != null) return widget.data!;
    final spans = (widget.textSpan! as TextSpan).children!.cast<TextSpan>();
    return [
      for (final s in spans)
        if (s.style?.color != Colors.transparent) s.text ?? '',
    ].join();
  }

  /// Returns the transparent suffix of a [Text] (or [Text.rich]) widget.
  String hiddenText(WidgetTester tester, Finder finder) {
    final widget = tester.widget<Text>(finder);
    if (widget.data != null) return '';
    final spans = (widget.textSpan! as TextSpan).children!.cast<TextSpan>();
    return [
      for (final s in spans)
        if (s.style?.color == Colors.transparent) s.text ?? '',
    ].join();
  }

  Finder box(String label) => find.byWidgetPredicate((w) => w is TextBox && w.label == label);
  Finder inBox(String label, String text) => find.descendant(of: box(label), matching: find.text(text));

  testWidgets('keeps the original and the translation in their own boxes, the translation larger', (tester) async {
    final live = await open(tester);
    live.say('سلام.', 'Hello.');
    live.say('خوبی؟', 'How are you?');
    await tester.pump();

    for (final text in ['Hello.', 'How are you?']) {
      expect(inBox('English', text), findsOneWidget);
      expect(inBox('Persian', text), findsNothing);
    }
    for (final text in ['سلام.', 'خوبی؟']) {
      expect(inBox('Persian', text), findsOneWidget);
      expect(inBox('English', text), findsNothing);
    }
    expect(tester.getSize(box('English')).height, greaterThan(tester.getSize(box('Persian')).height * 1.4));
    final sizes = [
      for (final f in [inBox('English', 'Hello.'), inBox('Persian', 'سلام.')]) tester.widget<Text>(f).style!.fontSize!,
    ];
    expect(sizes[0], greaterThan(sizes[1]));
  });

  testWidgets('follows the newest line, and stands still while the reader looks back', (tester) async {
    final live = await open(tester);
    for (var i = 0; i < 40; i++) {
      live.say('جمله $i', 'Sentence $i');
    }
    await tester.pump();
    expect(inBox('English', 'Sentence 39'), findsOneWidget);

    await tester.drag(inBox('English', 'Sentence 39'), const Offset(0, 300));
    await tester.pumpAndSettle();
    final seen = tester.getTopLeft(inBox('English', 'Sentence 34'));
    live.say('جمله 40', 'Sentence 40');
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(inBox('English', 'Sentence 34')), seen);

    await tester.tap(find.byTooltip('Newest'));
    await tester.pumpAndSettle();
    expect(inBox('English', 'Sentence 40').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Newest'), findsNothing);
  });

  testWidgets('the text size can be changed', (tester) async {
    final live = await open(tester);
    live.say('سلام.', 'Hello.');
    await tester.pump();
    double size() => tester.widget<Text>(inBox('English', 'Hello.')).style!.fontSize!;
    final before = size();
    await tester.tap(find.byTooltip('Text size'));
    await tester.pump();
    expect(size(), greaterThan(before));
  });

  testWidgets('a problem can be reported, with the last sentence only on request', (tester) async {
    final live = await open(tester);
    live.say('سلام.', 'Bye.');
    await tester.pump();
    await tester.tap(find.byTooltip('Report a problem'));
    await tester.pumpAndSettle();
    expect(live.state, LiveState.idle, reason: 'the microphone is off behind the form');
    expect(find.textContaining('Bye.'), findsNothing);
    await tester.tap(find.text('Add my last sentence'));
    await tester.pump();
    expect(find.textContaining('Persian: سلام.\nEnglish: Bye.'), findsOneWidget);
  });

  testWidgets('fits a small phone with large text, upright and on its side', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final size in const [Size(320, 568), Size(568, 320)]) {
      final live = await open(tester, size: size);
      live.say('سلام، امروز هوا خیلی خوب است.', 'Hello, the weather is very good today.');
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('loudness goes from silence to a clear voice', () {
    Uint8List tone(int height) =>
        Int16List.fromList([for (var i = 0; i < 1600; i++) i.isEven ? height : -height]).buffer.asUint8List();
    expect(LiveController.loudness(tone(0)), 0);
    expect(LiveController.loudness(tone(1000)), inExclusiveRange(0.3, 0.8));
    expect(LiveController.loudness(tone(12000)), 1);
  });

  test('the draft is never translated, only finished sentences once each in order', () async {
    final sound = _StepSound();
    final recognizer = _FakeRecognizer();
    final translator = _FakeTranslator();
    final live = LiveController(
      catalog: catalog,
      store: ModelStore(Directory('none')),
      pair: LanguagePair(catalog.language('en')!, catalog.language('de')!),
      sound: sound,
      keepScreenOn: (_) async {},
      recognizer: recognizer,
      translator: translator,
    );
    await live.start();

    recognizer.replies.addAll([
      [
        {
          'type': 'partial',
          'open': [
            {'text': 'Hello'},
          ],
          'tail': [
            {'text': 'there'},
          ],
        },
      ],
      [
        {
          'type': 'commit',
          'words': [
            {'text': 'Hello'},
          ],
        },
        {
          'type': 'partial',
          'open': [
            {'text': 'world'},
          ],
          'tail': const [],
        },
      ],
    ]);
    sound.sendStep();
    sound.sendStep();
    await Future<void>.delayed(Duration.zero);

    expect(live.transcript.draft, 'Hello world');
    expect(translator.translated, isEmpty);

    recognizer.replies.add([
      {
        'type': 'commit',
        'words': [
          {'text': 'world.'},
          {'text': 'Second'},
          {'text': 'sentence.'},
          {'text': 'Still'},
        ],
      },
    ]);
    sound.sendStep();
    await Future<void>.delayed(Duration.zero);

    expect(translator.translated, ['Hello world.', 'Second sentence.']);
    expect(live.transcript.sentences.map((s) => s.translation), ['T:Hello world.', 'T:Second sentence.']);
    expect(live.transcript.draft, 'Still');

    // Stopping finishes and translates the last sentence.
    await live.stop();
    expect(translator.translated, ['Hello world.', 'Second sentence.', 'Still']);
    expect(live.transcript.sentences.last.translation, 'T:Still');
    live.dispose();
  });

  test('a two-second pause finishes committed words, but never open words', () async {
    final sound = _StepSound();
    final recognizer = _FakeRecognizer();
    final translator = _FakeTranslator();
    final live = LiveController(
      catalog: catalog,
      store: ModelStore(Directory('none')),
      pair: LanguagePair(catalog.language('en')!, catalog.language('de')!),
      sound: sound,
      keepScreenOn: (_) async {},
      recognizer: recognizer,
      translator: translator,
    );
    await live.start();

    // 1. Committed words with empty open: stays open for 19 steps, finishes on the 20th.
    recognizer.replies.add([
      {
        'type': 'commit',
        'words': [
          {'text': 'Wait'},
          {'text': 'here'},
        ],
      },
    ]);
    sound.sendStep();
    for (var i = 0; i < LiveController.pauseSteps - 1; i++) {
      sound.sendStep();
    }
    await Future<void>.delayed(Duration.zero);
    expect(live.transcript.sentences, isEmpty);
    expect(translator.translated, isEmpty);

    sound.sendStep();
    await Future<void>.delayed(Duration.zero);
    expect(live.transcript.sentences.map((s) => s.text), ['Wait here']);
    expect(translator.translated, ['Wait here']);

    // 2. Open words present: even after more than 2 seconds, never finishes early, so later commit has no duplicates.
    recognizer.replies.add([
      {
        'type': 'commit',
        'words': [
          {'text': 'Going'},
        ],
      },
      {
        'type': 'partial',
        'open': [
          {'text': 'home'},
        ],
        'tail': const [],
      },
    ]);
    sound.sendStep();
    for (var i = 0; i < LiveController.pauseSteps + 5; i++) {
      sound.sendStep();
    }
    await Future<void>.delayed(Duration.zero);
    expect(live.transcript.sentences, hasLength(1));
    expect(live.transcript.draft, 'Going home');

    // Engine now commits the open word once and ends the sentence: no repeated word.
    recognizer.replies.add([
      {
        'type': 'commit',
        'words': [
          {'text': 'home.'},
        ],
      },
    ]);
    sound.sendStep();
    await Future<void>.delayed(Duration.zero);
    expect(live.transcript.sentences.map((s) => s.text), ['Wait here', 'Going home.']);
    expect(translator.translated, ['Wait here', 'Going home.']);

    await live.stop();
    live.dispose();
  });

  testWidgets('shows at most one quiet ellipsis while speaking or translating', (tester) async {
    final live = await open(tester);
    live.speak([
      {
        'type': 'partial',
        'open': [
          {'text': 'سلام'},
        ],
        'tail': const [],
      },
    ]);
    await tester.pump();
    expect(inBox('English', '…'), findsOneWidget);
    expect(inBox('Persian', 'سلام'), findsOneWidget);

    // Two untranslated sentences plus a live draft: still only one "…".
    live.transcript.sentences.addAll([Sentence('یک.'), Sentence('دو.')]);
    live.notifyListeners();
    await tester.pump();
    expect(inBox('English', '…'), findsOneWidget);
    final ellipsis = tester.widget<Text>(inBox('English', '…'));
    expect(ellipsis.style!.color!.a, lessThan(0.9));

    // Once all sentences are translated and draft is empty, the ellipsis disappears.
    live.transcript.clear();
    live.say('یک.', 'One.');
    await tester.pump();
    expect(inBox('English', '…'), findsNothing);
    expect(inBox('English', 'One.'), findsOneWidget);
  });

  testWidgets('reveals word by word without jumping, catches up, animates only once, and feeds accessibility/copy', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    final semantics = tester.ensureSemantics();
    try {
      final live = await open(tester);
      const sentence = 'One two three four';
      live.say('یک دو سه چهار', sentence);
      await tester.pump();

      final finder = inBox('English', sentence);
      expect(finder, findsOneWidget);
      // First word is visible right away; the rest are laid out transparently.
      expect(visibleText(tester, finder), 'One ');
      expect(hiddenText(tester, finder), 'two three four');
      final initialSize = tester.getSize(finder);

      // Screen readers and copy button get the full text immediately.
      expect(tester.getSemantics(finder).label, sentence);
      await tester.tap(find.byTooltip('Copy translation'));
      await tester.pump();
      expect(copied, sentence);

      // After 50 ms, second word is revealed and the box size did not jump.
      await tester.pump(const Duration(milliseconds: 50));
      expect(visibleText(tester, finder), 'One two ');
      expect(hiddenText(tester, finder), 'three four');
      expect(tester.getSize(finder), initialSize);

      // If a second sentence arrives while the first is still revealing, the first finishes at once.
      const second = 'Five six seven';
      live.say('پنج شش هفت', second);
      await tester.pump();
      expect(visibleText(tester, finder), sentence);
      expect(hiddenText(tester, finder), isEmpty);
      final secondFinder = inBox('English', second);
      expect(visibleText(tester, secondFinder), 'Five ');
      expect(hiddenText(tester, secondFinder), 'six seven');

      // Finish revealing the second sentence.
      await tester.pumpAndSettle();
      expect(visibleText(tester, secondFinder), second);
      expect(hiddenText(tester, secondFinder), isEmpty);

      // Changing text size does not re-animate.
      await tester.tap(find.byTooltip('Text size'));
      await tester.pump();
      expect(hiddenText(tester, secondFinder), isEmpty);

      // Rotating the screen does not re-animate.
      tester.view.physicalSize = const Size(915, 412);
      await tester.pump();
      expect(hiddenText(tester, secondFinder), isEmpty);

      // Scrolling off-screen and back does not re-animate.
      tester.view.physicalSize = const Size(412, 915);
      await tester.pump();
      for (var i = 0; i < 30; i++) {
        live.say('جمله $i', 'Extra line $i');
      }
      await tester.pumpAndSettle();
      await tester.drag(inBox('English', 'Extra line 29'), const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Newest'));
      await tester.pump();
      expect(hiddenText(tester, inBox('English', 'Extra line 29')), isEmpty);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('caps reveal time at 1.2 seconds for long sentences', (tester) async {
    final live = await open(tester);
    final long = List.generate(40, (i) => 'word$i').join(' ');
    live.say('جمله طولانی', long);
    await tester.pump();

    final finder = inBox('English', long);
    expect(hiddenText(tester, finder), isNotEmpty);

    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();
    expect(hiddenText(tester, finder), isEmpty);
    expect(visibleText(tester, finder), long);
  });

  testWidgets('shows translations at once when animations are turned off', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final live = await open(tester);
    const sentence = 'One two three four';
    live.say('یک دو سه چهار', sentence);
    await tester.pump();

    final finder = inBox('English', sentence);
    expect(visibleText(tester, finder), sentence);
    expect(hiddenText(tester, finder), isEmpty);
  });

  testWidgets('reveals right-to-left Persian translations without splitting words', (tester) async {
    final live = await open(tester, spoken: 'en', read: 'fa');
    const persian = 'سلام، می‌خواهم به خانه بروم.';
    live.say('Hello, I want to go home.', persian);
    await tester.pump();

    final finder = inBox('Persian', persian);
    expect(visibleText(tester, finder), 'سلام، ');
    expect(hiddenText(tester, finder), 'می‌خواهم به خانه بروم.');
    final directionality = tester.widget<Directionality>(
      find.ancestor(of: finder, matching: find.byType(Directionality)).first,
    );
    expect(directionality.textDirection, TextDirection.rtl);

    await tester.pump(const Duration(milliseconds: 50));
    expect(visibleText(tester, finder), 'سلام، می‌خواهم ');
    await tester.pumpAndSettle();
    expect(visibleText(tester, finder), persian);
  });

  test(
    'revealPieces splits spaceless scripts into small groups without breaking characters or Arabic/Persian words',
    () {
      // English & Persian/Arabic: split only at spaces, keeping ZWNJ and diacritics intact.
      expect(revealPieces('Hello world.'), ['Hello ', 'world.']);
      expect(revealPieces('سلام، می‌خواهم بروم.'), ['سلام، ', 'می‌خواهم ', 'بروم.']);
      expect(revealPieces('السَّلَامُ عَلَيْكُمْ'), ['السَّلَامُ ', 'عَلَيْكُمْ']);

      // Chinese & Japanese: small groups of characters, punctuation attached.
      final zh = revealPieces('今天天气很好，我们去散步吧。');
      expect(zh.length, greaterThan(3));
      expect(zh.join(), '今天天气很好，我们去散步吧。');

      final ja = revealPieces('今日はとてもいい天気ですね。');
      expect(ja.length, greaterThan(3));
      expect(ja.join(), '今日はとてもいい天気ですね。');

      // Thai: small groups of grapheme clusters, never splitting combining vowels/tones or SARA AM.
      const thaiText = 'สวัสดีครับน้ำร้อนมาก';
      final th = revealPieces(thaiText);
      expect(th.length, greaterThan(2));
      expect(th.join(), thaiText);
      for (final piece in th) {
        expect(piece.startsWith('\u0E31'), isFalse);
        expect(piece.startsWith('\u0E33'), isFalse);
        expect(piece.startsWith('\u0E35'), isFalse);
        expect(piece.startsWith('\u0E49'), isFalse);
      }

      // Surrogate pairs (CJK Extension B): never split a character.
      const extB = '𠀀𠀁𠀂𠀃';
      final extPieces = revealPieces(extB);
      expect(extPieces, ['𠀀𠀁', '𠀂𠀃']);
      expect(extPieces.join(), extB);
    },
  );
}
