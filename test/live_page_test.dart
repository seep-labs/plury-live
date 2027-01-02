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

  /// Returns the rendered opacity of a [Text] widget's foreground color.
  double textAlpha(WidgetTester tester, Finder finder) => tester.widget<Text>(finder).style!.color!.a;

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

  test(
    'throttles the muted live preview, translates finished sentences once each in order, and finishes on stop',
    () async {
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

      // First 3 steps (300 ms): does not jitter-translate partials yet.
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
        const [],
      ]);
      sound.sendStep();
      sound.sendStep();
      sound.sendStep();
      await Future<void>.delayed(Duration.zero);

      expect(live.transcript.draft, 'Hello world');
      expect(live.livePreview, isEmpty);
      expect(translator.translated, isEmpty);

      // 4th step (400 ms): first muted live preview appears; translatedText (for Copy) stays empty.
      sound.sendStep();
      await Future<void>.delayed(Duration.zero);
      expect(live.livePreview, 'T:Hello world');
      expect(live.translatedText, isEmpty);
      expect(translator.translated, ['Hello world']);

      // Further changes within previewSteps (800 ms) are throttled and not translated immediately.
      recognizer.replies.add([
        {
          'type': 'partial',
          'open': [
            {'text': 'world'},
            {'text': 'today'},
          ],
          'tail': const [],
        },
      ]);
      for (var i = 0; i < LiveController.previewSteps - 1; i++) {
        sound.sendStep();
      }
      await Future<void>.delayed(Duration.zero);
      expect(translator.translated, ['Hello world']);

      // Once previewSteps elapse, the muted preview refreshes once.
      sound.sendStep();
      await Future<void>.delayed(Duration.zero);
      expect(live.livePreview, 'T:Hello world today');
      expect(translator.translated, ['Hello world', 'Hello world today']);

      // Finishing sentences translates them in order and clears the stale preview.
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

      expect(live.transcript.sentences.map((s) => s.translation), ['T:Hello world.', 'T:Second sentence.']);
      expect(live.livePreview, isEmpty);
      expect(live.transcript.draft, 'Still');

      // Stopping finishes and translates the last sentence.
      await live.stop();
      expect(live.transcript.sentences.map((s) => s.translation), ['T:Hello world.', 'T:Second sentence.', 'T:Still']);
      expect(live.livePreview, isEmpty);
      live.dispose();
    },
  );

  test('a pause finishes committed words, but never open words', () async {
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

    // 1. Committed words with empty open: stays open until pauseSteps, finishes on that step.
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

    sound.sendStep();
    await Future<void>.delayed(Duration.zero);
    expect(live.transcript.sentences.map((s) => s.text), ['Wait here']);
    expect(live.transcript.sentences.single.translation, 'T:Wait here');

    // 2. Open words present: even past pauseSteps, never finishes early, so later commit has no duplicates.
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
    expect(live.transcript.sentences.last.translation, 'T:Going home.');

    await live.stop();
    live.dispose();
  });

  testWidgets('shows pulsing dots while waiting, then a muted italic preview that never enters Copy', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    final live = await open(tester);
    live.say('سلام.', 'Hello.');
    await tester.pumpAndSettle();

    live.speak([
      {
        'type': 'partial',
        'open': [
          {'text': 'چطوری'},
        ],
        'tail': const [],
      },
    ]);
    await tester.pump();
    expect(inBox('English', '...'), findsOneWidget);
    expect(inBox('Persian', 'چطوری'), findsOneWidget);

    // Two untranslated sentences plus a live draft: still only one waiting mark.
    live.transcript.sentences.addAll([Sentence('یک.'), Sentence('دو.')]);
    live.notifyListeners();
    await tester.pump();
    expect(inBox('English', '...'), findsOneWidget);

    // Once a muted live preview arrives, it replaces the dots and is visually softer/italic.
    live.livePreview = 'How are you';
    live.notifyListeners();
    await tester.pump();
    expect(inBox('English', '...'), findsNothing);
    final previewWidget = tester.widget<Text>(inBox('English', 'How are you'));
    final solidWidget = tester.widget<Text>(inBox('English', 'Hello.'));
    expect(previewWidget.style!.fontStyle, FontStyle.italic);
    expect(previewWidget.style!.fontSize!, lessThan(solidWidget.style!.fontSize!));
    expect(previewWidget.style!.color!.a, lessThan(solidWidget.style!.color!.a));

    // Copy button copies only settled translations, never the muted preview.
    await tester.tap(find.byTooltip('Copy translation'));
    await tester.pump();
    expect(copied, 'Hello.');
  });

  testWidgets('fades newly settled sentences gently once, and skips animation when disabled', (tester) async {
    final live = await open(tester);
    const sentence = 'One two three four';
    live.say('یک دو سه چهار', sentence);
    await tester.pump();

    final finder = inBox('English', sentence);
    expect(finder, findsOneWidget);
    expect(textAlpha(tester, finder), lessThan(0.5));

    await tester.pumpAndSettle();
    expect(textAlpha(tester, finder), closeTo(1.0, 0.01));

    // Changing text size or rotating does not re-fade an already-shown sentence.
    await tester.tap(find.byTooltip('Text size'));
    await tester.pump();
    expect(textAlpha(tester, finder), closeTo(1.0, 0.01));

    tester.view.physicalSize = const Size(915, 412);
    await tester.pump();
    expect(textAlpha(tester, finder), closeTo(1.0, 0.01));
  });

  testWidgets('shows translations and static ellipsis immediately when animations are turned off', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final live = await open(tester);
    const sentence = 'One two three four';
    live.say('یک دو سه چهار', sentence);
    live.speak([
      {
        'type': 'partial',
        'open': [
          {'text': 'بعدی'},
        ],
        'tail': const [],
      },
    ]);
    await tester.pump();

    expect(textAlpha(tester, inBox('English', sentence)), closeTo(1.0, 0.01));
    expect(inBox('English', '…'), findsOneWidget);
  });

  testWidgets('renders right-to-left Persian translations and muted preview cleanly', (tester) async {
    final live = await open(tester, spoken: 'en', read: 'fa');
    live.say('Hello.', 'سلام.');
    live.livePreview = 'می‌خواهم به خانه';
    live.notifyListeners();
    await tester.pumpAndSettle();

    final finder = inBox('Persian', 'می‌خواهم به خانه');
    expect(finder, findsOneWidget);
    final directionality = tester.widget<Directionality>(
      find.ancestor(of: finder, matching: find.byType(Directionality)).first,
    );
    expect(directionality.textDirection, TextDirection.rtl);
  });
}
