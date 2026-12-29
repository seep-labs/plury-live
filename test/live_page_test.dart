// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plury_live/catalog.dart';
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
}

void main() {
  final catalog = Catalog.parse(File('assets/catalog.json').readAsStringSync());

  Future<_Live> open(WidgetTester tester, {Size size = const Size(412, 915)}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final live = _Live(
      catalog: catalog,
      store: ModelStore(Directory('none')),
      pair: LanguagePair(catalog.language('fa')!, catalog.language('en')!),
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
}
