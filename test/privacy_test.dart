// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plury_live/ui/about_page.dart';
import 'package:plury_live/ui/privacy_page.dart';

void main() {
  test('the policy is shown as plain text', () {
    expect(policyBlocks('# Title\n\n## Part\nOne **bold**\nline, see [us](https://a.b).\n\n- first\n- second'), [
      (text: 'Part', heading: true, bullet: false),
      (text: 'One bold line, see us (https://a.b).', heading: false, bullet: false),
      (text: 'first', heading: false, bullet: true),
      (text: 'second', heading: false, bullet: true),
    ]);
  });

  testWidgets('the About page opens the privacy policy', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AboutPage()));
    await tester.tap(find.text('Privacy policy'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Seep Labs'), findsWidgets);
    expect(find.textContaining('microphone'), findsWidgets);
    expect(find.textContaining(RegExp(r'\*\*|\]\(|^#')), findsNothing);
  });
}
