// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plury_live/catalog.dart';
import 'package:plury_live/feedback.dart';
import 'package:plury_live/ui/feedback_page.dart';

/// Remembers what it is given instead of sending it.
class _Outbox extends FeedbackOutbox {
  _Outbox({required this.online}) : super(File('none'), appVersion: '1.2.3 (4)');

  final bool online;
  final sent = <FeedbackReport>[];

  @override
  Future<bool> send(FeedbackReport report) async {
    sent.add(report);
    return online;
  }
}

void main() {
  final catalog = Catalog.parse(File('assets/catalog.json').readAsStringSync());
  final pair = LanguagePair(catalog.language('fa')!, catalog.language('en')!);

  Future<_Outbox> open(WidgetTester tester, {bool online = true, String? sentence, FeedbackKind? kind}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(tester.view.reset);
    final outbox = _Outbox(online: online);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => FeedbackPage(outbox: outbox, pair: pair, kind: kind, lastSentence: () => sentence),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return outbox;
  }

  testWidgets('sends the message with its languages', (tester) async {
    final outbox = await open(tester);
    await tester.enterText(find.byType(TextField), ' The microphone stops ');
    await tester.pump();
    await tester.tap(find.text('Send'));
    expect(outbox.sent, isEmpty, reason: 'nobody said what it is about');

    await tester.tap(find.text('Another problem'));
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    final report = outbox.sent.single;
    expect((report.kind, report.message), (FeedbackKind.problem, 'The microphone stops'));
    expect((report.spoken, report.read), ('fa', 'en'));
    expect(find.textContaining('Thank you'), findsOneWidget);
    expect(find.byType(FeedbackPage), findsNothing);
  });

  testWidgets('what was said is added only on request', (tester) async {
    final outbox = await open(tester, sentence: 'Persian: سلام\nEnglish: Bye', kind: FeedbackKind.translation);
    expect(find.textContaining('سلام'), findsNothing);
    await tester.tap(find.text('Add my last sentence'));
    await tester.pump();
    expect(find.textContaining('سلام'), findsOneWidget);
    await tester.tap(find.byTooltip('Leave out the languages'));
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(outbox.sent.single.message, 'Persian: سلام\nEnglish: Bye');
    expect(outbox.sent.single.spoken, isNull);
  });

  testWidgets('says so when the message has to wait', (tester) async {
    final outbox = await open(tester, online: false, kind: FeedbackKind.idea);
    await tester.enterText(find.byType(TextField), 'Read it aloud');
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(outbox.sent.single.spoken, isNull);
    expect(find.textContaining('Saved on your phone'), findsOneWidget);
  });

  testWidgets('Android is named by its version alone', (tester) async {
    const channel = MethodChannel('app.plury.live/system');
    final messenger = tester.binding.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    messenger.setMockMethodCallHandler(channel, (call) async => call.method == 'androidVersion' ? '16' : null);
    expect(await FeedbackOutbox.androidSystem(), 'Android 16');
    messenger.setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'no'));
    expect(await FeedbackOutbox.androidSystem(), 'Android');
    messenger.setMockMethodCallHandler(channel, (call) async => throw MissingPluginException());
    expect(await FeedbackOutbox.androidSystem(), 'Android');
  });
}
