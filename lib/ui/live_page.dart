// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../catalog.dart';
import '../feedback.dart';
import '../live_controller.dart';
import '../transcript.dart';
import 'feedback_page.dart';
import 'text_box.dart';

/// Shows the translation in a large box, and what was said in a smaller one, while the user speaks.
class LivePage extends StatefulWidget {
  const LivePage({super.key, required this.controller, required this.feedback, required this.preferences});

  /// Belongs to this page, which disposes of it.
  final LiveController controller;
  final FeedbackOutbox feedback;
  final SharedPreferences preferences;

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const _textSizes = [22.0, 28.0, 36.0, 46.0];
  static const _msPerPiece = 50;
  static const _maxRevealMs = 1200;

  LiveController get _live => widget.controller;
  late int _textSize = (widget.preferences.getInt('textSize') ?? 1).clamp(0, _textSizes.length - 1);

  late final AnimationController _reveal = AnimationController(vsync: this)..addStatusListener(_onRevealStatus);
  final Set<Sentence> _shown = {};
  Sentence? _revealing;
  List<String> _pieces = const [];
  bool _disableAnimations = false;
  bool _dependenciesReady = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _live.addListener(_syncReveal);
    unawaited(_live.start());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _dependenciesReady = true;
    _disableAnimations = MediaQuery.disableAnimationsOf(context);
    _syncReveal();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Never listen while the app is out of sight.
    if (state == AppLifecycleState.paused) unawaited(_live.stop());
  }

  @override
  void dispose() {
    _live.removeListener(_syncReveal);
    _reveal.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _live.dispose();
    super.dispose();
  }

  void _syncReveal() {
    if (!_dependenciesReady) return;
    final translated = [
      for (final s in _live.transcript.sentences)
        if (s.translation != null) s,
    ];
    if (translated.isEmpty) {
      _shown.clear();
      _revealing = null;
      _pieces = const [];
      _reveal.stop();
      return;
    }
    _shown.retainAll(translated);
    final pending = [
      for (final s in translated)
        if (!_shown.contains(s)) s,
    ];
    if (pending.isEmpty) {
      _revealing = null;
      _pieces = const [];
      _reveal.stop();
      return;
    }
    if (_disableAnimations) {
      _shown.addAll(pending);
      _revealing = null;
      _pieces = const [];
      _reveal.stop();
      return;
    }
    // If more sentences are waiting, finish earlier ones at once so the display never falls behind.
    if (pending.length > 1) {
      _shown.addAll(pending.sublist(0, pending.length - 1));
    }
    final current = pending.last;
    if (identical(current, _revealing)) return;
    _revealing = current;
    _pieces = revealPieces(current.translation!);
    if (_pieces.length <= 1) {
      _shown.add(current);
      _revealing = null;
      _pieces = const [];
      _reveal.stop();
      return;
    }
    final ms = min((_pieces.length - 1) * _msPerPiece, _maxRevealMs);
    _reveal
      ..stop()
      ..duration = Duration(milliseconds: ms)
      ..forward(from: 0);
  }

  void _onRevealStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (_revealing case final sentence?) {
      _shown.add(sentence);
      _revealing = null;
      _pieces = const [];
    }
    if (mounted) setState(() {});
  }

  int _visibleLength() {
    final count = (_reveal.value * (_pieces.length - 1) + 1e-9).floor().clamp(0, _pieces.length - 1) + 1;
    var length = 0;
    for (var i = 0; i < count; i++) {
      length += _pieces[i].length;
    }
    return length;
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
  }

  Future<void> _report() async {
    // Never listen behind another page.
    await _live.stop();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FeedbackPage(
          outbox: widget.feedback,
          pair: _live.pair,
          kind: FeedbackKind.translation,
          lastSentence: _lastSentence,
        ),
      ),
    );
  }

  String? _lastSentence() {
    final sentence = _live.transcript.sentences.lastOrNull;
    if (sentence == null) return null;
    return [
      '${_live.pair.spoken.name}: ${sentence.text}',
      if (sentence.translation case final translation?) '${_live.pair.read.name}: $translation',
    ].join('\n');
  }

  void _changeTextSize() {
    setState(() => _textSize = (_textSize + 1) % _textSizes.length);
    unawaited(widget.preferences.setInt('textSize', _textSize));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _live,
    builder: (context, _) {
      final boxes = [
        Expanded(flex: 5, child: _translation()),
        const SizedBox.square(dimension: 12),
        Expanded(flex: 3, child: _original()),
      ];
      final wide = MediaQuery.orientationOf(context) == Orientation.landscape;
      final button = _MicButton(live: _live);
      return Scaffold(
        appBar: AppBar(
          title: _Direction(pair: _live.pair),
          actions: [
            IconButton(
              tooltip: 'Report a problem',
              icon: const Icon(Icons.feedback_outlined),
              onPressed: _live.state == LiveState.idle || _live.state == LiveState.listening ? _report : null,
            ),
            IconButton(
              tooltip: 'Clear',
              icon: const Icon(Icons.delete_outline),
              onPressed: _live.state == LiveState.idle && !_live.transcript.isEmpty ? _live.clear : null,
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Column(
              children: [
                if (_live.error case final error?) _Problem(text: error, onRetry: _live.start),
                Expanded(
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ...boxes,
                            const SizedBox(width: 12),
                            Center(child: button),
                          ],
                        )
                      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: boxes),
                ),
                if (!wide) ...[const SizedBox(height: 12), button],
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _translation() {
    final colors = Theme.of(context).colorScheme;
    final transcript = _live.transcript;
    final language = _live.pair.read;
    final translated = [
      for (final s in transcript.sentences)
        if (s.translation != null) s,
    ];
    final waiting =
        _live.error == null &&
        (transcript.draft.trim().isNotEmpty || transcript.sentences.any((s) => s.translation == null));
    return ListenableBuilder(
      listenable: _reveal,
      builder: (context, _) {
        final revealIndex = _revealing == null ? -1 : translated.indexOf(_revealing!);
        return TextBox(
          label: language.name,
          language: language,
          background: colors.inverseSurface,
          foreground: colors.onInverseSurface,
          fontSize: _textSizes[_textSize],
          fontWeight: FontWeight.w500,
          lines: [for (final s in translated) s.translation!],
          waiting: waiting,
          revealIndex: revealIndex,
          revealedCharacters: revealIndex < 0 ? null : _visibleLength(),
          hint: switch (_live.state) {
            LiveState.starting => 'Getting ready…',
            LiveState.listening => 'Speak ${_live.pair.spoken.name} now.\nThe translation appears here.',
            _ => 'Tap the microphone and speak ${_live.pair.spoken.name}.',
          },
          actions: [
            IconButton(tooltip: 'Text size', icon: const Icon(Icons.format_size), onPressed: _changeTextSize),
            IconButton(
              tooltip: 'Copy translation',
              icon: const Icon(Icons.copy_outlined),
              onPressed: _live.translatedText.isEmpty ? null : () => _copy(_live.translatedText),
            ),
          ],
        );
      },
    );
  }

  Widget _original() {
    final colors = Theme.of(context).colorScheme;
    final transcript = _live.transcript;
    final language = _live.pair.spoken;
    final draft = transcript.draft.trim();
    return TextBox(
      label: language.name,
      language: language,
      background: colors.surfaceContainerLow,
      foreground: colors.onSurface,
      border: colors.outlineVariant,
      fontSize: 17,
      lines: [for (final s in transcript.sentences) s.text, if (draft.isNotEmpty) draft],
      hint: 'What you say appears here.',
      actions: [
        IconButton(
          tooltip: 'Copy original',
          icon: const Icon(Icons.copy_outlined),
          onPressed: _live.spokenText.isEmpty ? null : () => _copy(_live.spokenText),
        ),
      ],
    );
  }
}

class _Direction extends StatelessWidget {
  const _Direction({required this.pair});

  final LanguagePair pair;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${pair.spoken.name} to ${pair.read.name}',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(pair.spoken.name, overflow: TextOverflow.ellipsis)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Icon(Icons.arrow_forward, size: 18, color: Theme.of(context).colorScheme.primary),
        ),
        Flexible(child: Text(pair.read.name, overflow: TextOverflow.ellipsis)),
      ],
    ),
  );
}

class _Problem extends StatelessWidget {
  const _Problem({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: BoxDecoration(color: colors.errorContainer, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: TextStyle(color: colors.onErrorContainer)),
          ),
          TextButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}

/// Starts and stops. While listening, a ring around it follows the voice, to show that the microphone hears it.
class _MicButton extends StatelessWidget {
  const _MicButton({required this.live});

  final LiveController live;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final listening = live.state == LiveState.listening;
    final busy = live.state == LiveState.starting || live.state == LiveState.stopping;
    final color = listening ? colors.tertiary : colors.primary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 100,
          child: Stack(
            alignment: Alignment.center,
            children: [
              ValueListenableBuilder(
                valueListenable: live.level,
                builder: (context, level, _) => AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: listening ? 76 + 24 * level : 72,
                  height: listening ? 76 + 24 * level : 72,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.25)),
                ),
              ),
              SizedBox.square(
                dimension: 72,
                child: IconButton.filled(
                  tooltip: listening ? 'Stop' : 'Start',
                  iconSize: 34,
                  style: IconButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: listening ? colors.onTertiary : colors.onPrimary,
                  ),
                  onPressed: busy ? null : (listening ? live.stop : live.start),
                  icon: busy
                      ? const SizedBox.square(dimension: 28, child: CircularProgressIndicator(strokeWidth: 3))
                      : Icon(listening ? Icons.stop_rounded : Icons.mic),
                ),
              ),
            ],
          ),
        ),
        Text(switch (live.state) {
          LiveState.idle => 'Tap to speak',
          LiveState.starting => 'Getting ready…',
          LiveState.listening => 'Listening',
          LiveState.stopping => 'Finishing…',
        }, style: theme.textTheme.labelLarge?.copyWith(color: colors.onSurfaceVariant)),
      ],
    );
  }
}
