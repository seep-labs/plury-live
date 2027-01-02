// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../catalog.dart';
import '../feedback.dart';
import '../live_controller.dart';
import '../model_store.dart';
import 'about_page.dart';
import 'brand.dart';
import 'downloads_page.dart';
import 'feedback_page.dart';
import 'format.dart';
import 'language_picker.dart';
import 'live_page.dart';
import 'settings_page.dart';

/// The first screen: choose two languages, download their models, start.
class LanguagesPage extends StatefulWidget {
  const LanguagesPage({
    super.key,
    required this.catalog,
    required this.store,
    required this.feedback,
    required this.preferences,
  });

  final Catalog catalog;
  final ModelStore store;
  final FeedbackOutbox feedback;
  final SharedPreferences preferences;

  @override
  State<LanguagesPage> createState() => _LanguagesPageState();
}

class _LanguagesPageState extends State<LanguagesPage> {
  late Language? _spoken = widget.catalog.language(widget.preferences.getString('spoken'));
  late Language? _read = widget.catalog.language(widget.preferences.getString('read'));
  late TranslationEngine _engine = TranslationEngine.parse(widget.preferences.getString('engine'));
  int? _received;
  String? _error;

  LanguagePair? get _pair => switch ((_spoken, _read)) {
    (final spoken?, final read?) when spoken.canBeSpoken && read.canBeRead && spoken.code != read.code => LanguagePair(
      spoken,
      read,
    ),
    _ => null,
  };

  bool get _downloading => _received != null;

  Future<void> _choose({required bool spoken}) async {
    final other = spoken ? _read : _spoken;
    final chosen = await pickLanguage(
      context,
      title: spoken ? 'I speak' : 'Translate to',
      languages: [
        for (final l in widget.catalog.languages)
          if (spoken ? l.canBeSpoken : l.canBeRead) l,
      ],
      onPhone: (l) => switch (_engine) {
        TranslationEngine.tinyTranslate =>
          l.tinyTranslate != null
              ? widget.store.has(widget.catalog.tinyTranslateCore) &&
                    widget.store.has(l.tinyTranslate!) &&
                    (!spoken || widget.store.has(l.speech!))
              : (spoken ? [l.speech!, ?l.toEnglish] : [?l.fromEnglish]).every(widget.store.has) &&
                    !(l.isEnglish && !spoken),
        TranslationEngine.mozilla =>
          (spoken ? [l.speech!, ?l.toEnglish] : [?l.fromEnglish]).every(widget.store.has) && !(l.isEnglish && !spoken),
      },
      selected: spoken ? _spoken : _read,
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _error = null;
      final previous = spoken ? _spoken : _read;
      if (spoken) _spoken = chosen;
      if (!spoken) _read = chosen;
      // Choosing the other side's language swaps the two, when that works.
      if (chosen.code == other?.code) {
        final swapped = (previous != null && (spoken ? previous.canBeRead : previous.canBeSpoken)) ? previous : null;
        if (spoken) _read = swapped;
        if (!spoken) _spoken = swapped;
      }
    });
    _save();
  }

  bool get _canSwap => (_spoken?.canBeRead ?? true) && (_read?.canBeSpoken ?? true) && (_spoken ?? _read) != null;

  void _swap() {
    setState(() {
      final spoken = _spoken;
      _spoken = _read;
      _read = spoken;
      _error = null;
    });
    _save();
  }

  void _save() {
    for (final (key, language) in [('spoken', _spoken), ('read', _read)]) {
      unawaited(language == null ? widget.preferences.remove(key) : widget.preferences.setString(key, language.code));
    }
  }

  Future<void> _download(List<ModelPack> packs) async {
    setState(() {
      _received = 0;
      _error = null;
    });
    try {
      await widget.store.download(
        packs,
        onProgress: (n) {
          if (mounted) setState(() => _received = n);
        },
      );
    } on DownloadCancelled {
      // The user knows.
    } on Exception catch (e) {
      debugPrint('Download failed: $e');
      if (mounted) setState(() => _error = 'The download did not finish. Check your connection and try again.');
    }
    if (mounted) setState(() => _received = null);
  }

  void _setEngine(TranslationEngine engine) {
    setState(() {
      _engine = engine;
      _error = null;
    });
    unawaited(widget.preferences.setString('engine', engine.id));
  }

  void _start(LanguagePair pair) {
    _open(
      LivePage(
        controller: LiveController(catalog: widget.catalog, store: widget.store, pair: pair, engine: _engine),
        feedback: widget.feedback,
        preferences: widget.preferences,
      ),
    );
  }

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) => CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const PluryLiveLogo(),
                          const Spacer(),
                          IconButton(
                            tooltip: 'Settings',
                            icon: const Icon(Icons.tune),
                            onPressed: _downloading
                                ? null
                                : () => _open(
                                    SettingsPage(catalog: widget.catalog, engine: _engine, onChanged: _setEngine),
                                  ),
                          ),
                          IconButton(
                            tooltip: 'Downloaded languages',
                            icon: const Icon(Icons.download_done),
                            onPressed: _downloading
                                ? null
                                : () => _open(DownloadsPage(catalog: widget.catalog, store: widget.store)),
                          ),
                          IconButton(
                            tooltip: 'About',
                            icon: const Icon(Icons.info_outline),
                            onPressed: () => _open(const AboutPage()),
                          ),
                        ],
                      ),
                      const SizedBox(height: 32),
                      Text('Speak, and read it in another language.', style: theme.textTheme.headlineMedium),
                      const SizedBox(height: 24),
                      _languages(),
                      const SizedBox(height: 20),
                      if (_pair case final pair?)
                        ..._action(pair)
                      else
                        Text('Choose both languages to begin.', style: _quiet, textAlign: TextAlign.center),
                      if (_error case final error?)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text(error, style: TextStyle(color: theme.colorScheme.error)),
                        ),
                      const SizedBox(height: 32),
                      const Spacer(),
                      Center(
                        child: TextButton.icon(
                          onPressed: () => _open(FeedbackPage(outbox: widget.feedback, pair: _pair)),
                          icon: const Icon(Icons.feedback_outlined),
                          label: const Text('Send feedback'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Center(child: SeepLabsLogo()),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  TextStyle? get _quiet {
    final theme = Theme.of(context);
    return theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.4);
  }

  Widget _languages() {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Stack(
        alignment: AlignmentDirectional.centerEnd,
        children: [
          Column(
            children: [
              _LanguageButton(
                label: 'I speak',
                language: _spoken,
                onTap: _downloading ? null : () => _choose(spoken: true),
              ),
              Divider(height: 1, color: colors.outlineVariant),
              _LanguageButton(
                label: 'Translate to',
                language: _read,
                onTap: _downloading ? null : () => _choose(spoken: false),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 16),
            child: IconButton.filledTonal(
              tooltip: 'Swap languages',
              icon: const Icon(Icons.swap_vert),
              onPressed: _canSwap && !_downloading ? _swap : null,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _action(LanguagePair pair) {
    final activeEngine = widget.catalog.effectiveEngine(pair, _engine);
    final missing = widget.store.missing(widget.catalog.packsFor(pair, engine: activeEngine));
    final size = missing.fold(0, (sum, pack) => sum + pack.size);
    if (_received case final received?) {
      return [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(minHeight: 10, value: _total == 0 ? null : received / _total),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(child: Text('Downloading: ${megabytes(received)} of ${megabytes(_total)}', style: _quiet)),
            TextButton(onPressed: widget.store.cancel, child: const Text('Cancel')),
          ],
        ),
      ];
    }
    return [
      if (missing.isEmpty)
        FilledButton.icon(onPressed: () => _start(pair), icon: const Icon(Icons.mic), label: const Text('Start'))
      else
        FilledButton.icon(
          onPressed: () {
            _total = size;
            unawaited(_download(missing));
          },
          icon: const Icon(Icons.download),
          label: Text('Download (${megabytes(size)})'),
        ),
      const SizedBox(height: 16),
      if (activeEngine == TranslationEngine.mozilla && _engine == TranslationEngine.mozilla)
        const _Note(icon: Icons.tune, text: 'Using Mozilla (Fast). Change in Settings.'),
      _Note(
        icon: Icons.lock_outline,
        text: missing.isEmpty
            ? 'Works offline. What you say stays on your phone.'
            : 'You need the internet once. After that it works offline, and what you say stays on your phone.',
      ),
      if (activeEngine == TranslationEngine.mozilla && pair.goesThroughEnglish)
        _Note(
          icon: Icons.alt_route,
          text:
              '${pair.spoken.name} is translated to ${pair.read.name} through English, so it is a little less accurate.',
        ),
    ];
  }

  int _total = 0;
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: color, height: 1.4)),
          ),
        ],
      ),
    );
  }
}

class _LanguageButton extends StatelessWidget {
  const _LanguageButton({required this.label, required this.language, required this.onTap});

  final String label;
  final Language? language;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      child: Padding(
        // Room at the end for the swap button.
        padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 76, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: theme.textTheme.labelLarge?.copyWith(color: quiet)),
            const SizedBox(height: 4),
            Row(
              children: [
                Flexible(
                  child: Text(
                    language?.name ?? 'Choose a language',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: language == null ? quiet : null,
                    ),
                  ),
                ),
                Icon(Icons.expand_more, color: quiet),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
