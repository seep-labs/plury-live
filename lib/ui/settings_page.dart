// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';

import '../catalog.dart';
import 'format.dart';

/// Lets the user choose between TinyTranslate and Mozilla's models.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.catalog, required this.engine, required this.onChanged});

  final Catalog catalog;
  final TranslationEngine engine;
  final ValueChanged<TranslationEngine> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Translation model')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
            child: Text(
              'Choose which offline engine translates your speech. You can switch at any time.',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.4),
            ),
          ),
          _EngineOption(
            title: 'TinyTranslate (Recommended)',
            subtitle:
                'Fast, high quality, and direct across languages without English pivot '
                '(${megabytes(catalog.tinyTranslateCore.size)} core + ~17 MB per language).',
            selected: engine == TranslationEngine.tinyTranslate,
            onTap: () {
              onChanged(TranslationEngine.tinyTranslate);
              Navigator.of(context).pop();
            },
          ),
          const SizedBox(height: 12),
          _EngineOption(
            title: 'Mozilla (Fast)',
            subtitle: 'Small download per language (~15–25 MB). Instant, pivots through English for other pairs.',
            selected: engine == TranslationEngine.mozilla,
            onTap: () {
              onChanged(TranslationEngine.mozilla);
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    );
  }
}

class _EngineOption extends StatelessWidget {
  const _EngineOption({required this.title, required this.subtitle, required this.selected, required this.onTap});

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Material(
      color: colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: selected ? colors.primary : colors.outlineVariant, width: selected ? 2 : 1),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected ? colors.primary : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
