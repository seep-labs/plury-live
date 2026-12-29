// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';

import '../catalog.dart';

/// Lets the user choose one of [languages]. Those already [onPhone] come first.
Future<Language?> pickLanguage(
  BuildContext context, {
  required String title,
  required List<Language> languages,
  required bool Function(Language) onPhone,
  Language? selected,
}) => Navigator.of(context).push(
  MaterialPageRoute<Language>(
    fullscreenDialog: true,
    builder: (_) => _LanguagePicker(
      title: title,
      languages: [...languages.where(onPhone), ...languages.where((l) => !onPhone(l))],
      onPhone: languages.where(onPhone).toSet(),
      selected: selected,
    ),
  ),
);

class _LanguagePicker extends StatefulWidget {
  const _LanguagePicker({required this.title, required this.languages, required this.onPhone, required this.selected});

  final String title;
  final List<Language> languages;
  final Set<Language> onPhone;
  final Language? selected;

  @override
  State<_LanguagePicker> createState() => _LanguagePickerState();
}

class _LanguagePickerState extends State<_LanguagePicker> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final found = [
      for (final l in widget.languages)
        if ('${l.name}\n${l.nativeName}'.toLowerCase().contains(_search)) l,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search languages'),
              onChanged: (text) => setState(() => _search = text.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: found.isEmpty
                ? const Center(child: Text('No language with that name here.'))
                : ListView.builder(
                    itemCount: found.length,
                    itemBuilder: (context, i) {
                      final language = found[i];
                      final selected = language.code == widget.selected?.code;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                        selected: selected,
                        title: Text(language.name),
                        subtitle: language.nativeName == language.name ? null : Text(language.nativeName),
                        trailing: selected
                            ? const Icon(Icons.check)
                            : widget.onPhone.contains(language)
                            ? Tooltip(
                                message: 'On this phone',
                                child: Icon(Icons.download_done, size: 20, color: colors.onSurfaceVariant),
                              )
                            : null,
                        onTap: () => Navigator.of(context).pop(language),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
