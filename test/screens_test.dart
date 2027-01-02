// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plury_live/catalog.dart';
import 'package:plury_live/feedback.dart';
import 'package:plury_live/main.dart';
import 'package:plury_live/model_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final catalog = Catalog.parse(File('assets/catalog.json').readAsStringSync());
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync('plury_live_test'));
  tearDown(() => folder.deleteSync(recursive: true));

  Future<void> open(WidgetTester tester, {String? spoken, String? read, List<String> downloaded = const []}) async {
    SharedPreferences.setMockInitialValues({'spoken': ?spoken, 'read': ?read});
    final store = ModelStore(folder);
    addTearDown(store.dispose);
    for (final id in downloaded) {
      for (final file in catalog.packs[id]!.files) {
        store.fileFor(file).createSync(recursive: true);
      }
    }
    await tester.pumpWidget(
      PluryLiveApp(
        catalog: catalog,
        store: store,
        feedback: FeedbackOutbox(File('${folder.path}/feedback.json'), appVersion: '1.2.3 (4)'),
        preferences: await SharedPreferences.getInstance(),
      ),
    );
  }

  testWidgets('choosing two languages shows what the download weighs', (tester) async {
    await open(tester);
    expect(find.text('Choose both languages to begin.'), findsOneWidget);

    await tester.tap(find.text('I speak'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'فارسی');
    await tester.pump();
    await tester.tap(find.text('Persian'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Translate to'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'germ');
    await tester.pump();
    await tester.tap(find.text('German'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Download ('), findsOneWidget);
    // TinyTranslate is the default and translates directly without pivoting through English.
    expect(find.textContaining('through English'), findsNothing);
  });

  testWidgets('remembers the languages, and starts without a download when the models are there', (tester) async {
    await open(
      tester,
      spoken: 'fa',
      read: 'en',
      downloaded: ['vad', 'speech/fa', 'tinytranslate/core', 'tinytranslate/fa', 'tinytranslate/en'],
    );
    expect(find.text('Persian'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);

    await tester.tap(find.byTooltip('Swap languages'));
    await tester.pump();
    // Swapping to English speech needs the English speech pack.
    expect(find.textContaining('Download ('), findsOneWidget);
  });

  testWidgets('a language that cannot be spoken is not offered for speaking', (tester) async {
    await open(tester, read: 'ca');
    await tester.tap(find.text('I speak'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'catalan');
    await tester.pump();
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('downloaded models can be deleted', (tester) async {
    await open(tester, spoken: 'fa', read: 'en', downloaded: ['vad', 'speech/fa', 'translation/fa-en']);
    await tester.tap(find.byTooltip('Downloaded languages'));
    await tester.pumpAndSettle();
    expect(find.text('Persian to English'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('Delete').first);
      final deleted = Directory('${folder.path}/speech/fa');
      for (var i = 0; i < 100 && deleted.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(find.text('Speech: Persian'), findsNothing);
    expect(find.text('Persian to English'), findsOneWidget);
  });

  testWidgets('switching translation engine in Settings persists and switches required packs', (tester) async {
    await open(tester, spoken: 'fa', read: 'de', downloaded: ['vad', 'speech/fa']);
    // Default is TinyTranslate (no English pivot).
    expect(find.textContaining('through English'), findsNothing);

    // Switch to Mozilla (Fast): shows English pivot warning.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('TinyTranslate (Recommended)'), findsOneWidget);
    expect(find.text('Mozilla (Fast)'), findsOneWidget);

    await tester.tap(find.text('Mozilla (Fast)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('through English'), findsOneWidget);

    // Switch back to TinyTranslate: direct translation again.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TinyTranslate (Recommended)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('through English'), findsNothing);
  });
}
