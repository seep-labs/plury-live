// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../catalog.dart';

/// A box with everything said so far in one language. It follows the newest line until the reader scrolls back.
class TextBox extends StatefulWidget {
  const TextBox({
    super.key,
    required this.label,
    required this.language,
    required this.lines,
    required this.hint,
    required this.background,
    required this.foreground,
    required this.fontSize,
    this.fontWeight,
    this.border,
    this.preview = '',
    this.waiting = false,
    this.fadeIndex = -1,
    this.fadeOpacity = 1,
    this.actions = const [],
  });

  final String label;
  final Language language;
  final List<String> lines;

  /// Shown while there are no lines, no preview, and nothing is waiting.
  final String hint;
  final Color background;
  final Color foreground;
  final Color? border;
  final double fontSize;
  final FontWeight? fontWeight;

  /// Muted live preview of the sentence still being spoken.
  final String preview;

  /// Shows one quiet pulsing "…" line when [preview] is empty and a sentence is spoken or being translated.
  final bool waiting;

  /// Index in [lines] of a newly settled line fading in, or -1 if all are solid.
  final int fadeIndex;

  /// Opacity (0 to 1) of `lines[fadeIndex]`.
  final double fadeOpacity;
  final List<Widget> actions;

  @override
  State<TextBox> createState() => _TextBoxState();
}

class _TextBoxState extends State<TextBox> {
  final _scroll = ScrollController();

  /// What the reader scrolled back in. It stands still while new lines arrive.
  ({List<String> lines, String preview, bool waiting})? _reading;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TextBox old) {
    super.didUpdateWidget(old);
    if (widget.lines.isEmpty && widget.preview.isEmpty && !widget.waiting) _reading = null;
  }

  void _onScroll() {
    // The list is reversed: zero is the newest line.
    final back = _scroll.offset > 24;
    if (back == (_reading != null)) return;
    setState(() => _reading = back ? (lines: widget.lines, preview: widget.preview, waiting: widget.waiting) : null);
  }

  void _showNewest() {
    setState(() => _reading = null);
    _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = widget.foreground.withValues(alpha: 0.72);
    final lines = _reading?.lines ?? widget.lines;
    final preview = _reading?.preview ?? widget.preview;
    final waiting = _reading?.waiting ?? widget.waiting;
    final hasTail = preview.isNotEmpty || waiting;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: widget.background,
        borderRadius: BorderRadius.circular(24),
        border: widget.border == null ? null : Border.all(color: widget.border!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IconButtonTheme(
            data: IconButtonThemeData(
              style: IconButton.styleFrom(
                foregroundColor: quiet,
                disabledForegroundColor: widget.foreground.withValues(alpha: 0.3),
                iconSize: 20,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.label,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(color: quiet),
                    ),
                  ),
                  ...widget.actions,
                ],
              ),
            ),
          ),
          Expanded(
            child: lines.isEmpty && !hasTail
                ? SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                    child: Text(
                      widget.hint,
                      style: TextStyle(color: quiet, fontSize: widget.fontSize.clamp(0, 24), height: 1.35),
                    ),
                  )
                : Stack(
                    children: [
                      Align(alignment: Alignment.topCenter, child: _list(lines, preview, waiting)),
                      if (_reading != null)
                        PositionedDirectional(
                          end: 12,
                          bottom: 12,
                          child: FloatingActionButton.small(
                            heroTag: null,
                            tooltip: 'Newest',
                            onPressed: _showNewest,
                            child: const Icon(Icons.arrow_downward),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _list(List<String> lines, String preview, bool waiting) {
    final hasTail = preview.isNotEmpty || waiting;
    final count = lines.length + (hasTail ? 1 : 0);
    return Directionality(
      textDirection: widget.language.isRightToLeft ? TextDirection.rtl : TextDirection.ltr,
      // Shrinks, so the first lines start at the top; reversed, so the newest stays in view after that.
      child: ListView.builder(
        controller: _scroll,
        reverse: true,
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        itemCount: count,
        itemBuilder: (context, i) {
          final isTail = hasTail && i == 0;
          final lineIndex = hasTail ? lines.length - i : lines.length - 1 - i;
          final isNewest = !isTail && lineIndex == lines.length - 1;
          final alpha = isTail
              ? 0.62
              : (isNewest ? 1.0 : 0.72) * (lineIndex == widget.fadeIndex ? widget.fadeOpacity : 1.0);
          final style = TextStyle(
            color: widget.foreground.withValues(alpha: alpha),
            fontSize: isTail && preview.isNotEmpty ? widget.fontSize * 0.86 : widget.fontSize,
            fontWeight: isTail && preview.isNotEmpty ? FontWeight.w400 : widget.fontWeight,
            fontStyle: isTail && preview.isNotEmpty ? FontStyle.italic : null,
            height: 1.35,
          );
          return Padding(
            padding: EdgeInsets.only(top: i == count - 1 ? 0 : widget.fontSize * 0.45),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: isTail
                  ? (preview.isNotEmpty ? Text(preview, style: style) : _WaitingDots(style: style))
                  : Text(lines[lineIndex], style: style),
            ),
          );
        },
      ),
    );
  }
}

/// Three quiet dots that breathe in a slow wave while waiting for the next sentence.
class _WaitingDots extends StatefulWidget {
  const _WaitingDots({required this.style});

  final TextStyle style;

  @override
  State<_WaitingDots> createState() => _WaitingDotsState();
}

class _WaitingDotsState extends State<_WaitingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  bool _disableAnimations = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (_disableAnimations) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_disableAnimations) return Text('…', style: widget.style);
    final baseColor = widget.style.color!;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final t = _pulse.value;
        return Text.rich(
          TextSpan(
            children: [
              for (var i = 0; i < 3; i++)
                TextSpan(
                  text: '.',
                  style: TextStyle(color: baseColor.withValues(alpha: _dotAlpha(t, i))),
                ),
            ],
          ),
          style: widget.style,
          semanticsLabel: '…',
        );
      },
    );
  }

  static double _dotAlpha(double t, int index) {
    final phase = (t - index * 0.16) % 1.0;
    final wave = phase < 0.5 ? 0.5 - 0.5 * cos(phase * 2 * pi) : 0.0;
    return 0.25 + 0.53 * wave;
  }
}
