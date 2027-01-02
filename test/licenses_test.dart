// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plury_live/ui/about_page.dart';

void main() {
  testWidgets('the licence page has the app, its engines and their parts', (tester) async {
    registerLicenses();
    final entries = await tester.runAsync(() => LicenseRegistry.licenses.toList());
    final packages = {for (final entry in entries!) ...entry.packages};
    expect(
      packages,
      containsAll(['Plury Live', 'Speech and translation', 'TinyTranslate', 'Marian', 'ruy', 'PCRE2', 'zlib']),
    );
    for (final entry in entries) {
      expect(entry.paragraphs, isNotEmpty, reason: '${entry.packages}');
    }
  });
}
