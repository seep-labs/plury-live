// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'brand.dart';
import 'privacy_page.dart';

/// Adds the app's own licence, and those of the engines and models, to Flutter's list.
void registerLicenses() => LicenseRegistry.addLicense(() async* {
  for (final (name, file) in [('Plury Live', 'LICENSE'), ('Speech and translation', 'THIRD_PARTY_NOTICES.md')]) {
    yield LicenseEntryWithLineBreaks([name], await rootBundle.loadString(file));
  }
  // Written by tool/collect_licenses.py: a line "==== Name", then the licence.
  for (final section in (await rootBundle.loadString(
    'assets/engine_licenses.txt',
  )).split(RegExp('^==== ', multiLine: true))) {
    final end = section.indexOf('\n');
    if (end > 0) yield LicenseEntryWithLineBreaks([section.substring(0, end)], section.substring(end + 1).trim());
  }
});

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 16),
          const Center(child: PluryLiveLogo(height: 64)),
          const SizedBox(height: 32),
          Text(
            'Speak in one language and read it in another. Your voice and your words stay on your phone: '
            'after the first download, Plury Live works without the internet.',
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.45),
          ),
          const SizedBox(height: 16),
          Text(
            'Plury Live is free software under the GNU General Public License, version 3 or later. '
            'It comes without any warranty.',
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.45),
          ),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PrivacyPage())),
            child: const Text('Privacy policy'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => showLicensePage(context: context, applicationName: 'Plury Live'),
            child: const Text('Licences'),
          ),
          const SizedBox(height: 48),
          Center(child: Text('Made by', style: theme.textTheme.labelMedium)),
          const SizedBox(height: 12),
          const Center(child: SeepLabsLogo(height: 48)),
        ],
      ),
    );
  }
}
