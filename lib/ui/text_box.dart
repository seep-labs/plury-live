// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';

import '../catalog.dart';

final _wordRun = RegExp(r'\s*\S+\s*');
final _spacelessScript = RegExp(
  r'[\u0E00-\u0E7F\u3040-\u30FF\u3400-\u4DBF\u4E00-\u9FFF\uF900-\uFAFF\u{20000}-\u{2FA1F}]',
  unicode: true,
);
final _thai = RegExp(r'[\u0E00-\u0E7F]');
final _opening = RegExp(r'''^[\s"'“‘«(\[{「『【（《〈]+$''');
final _attachToPrevious = RegExp(r'''^[\s\u0E33.,!?;:،؛。，、！？；："'”’»)\]}」』】）》〉]+$''');

/// Splits a translated sentence into words, or small character groups for scripts written without spaces.
/// Never splits a grapheme cluster or an Arabic/Persian word. Concatenating the pieces gives [text].
List<String> revealPieces(String text) {
  if (text.isEmpty) return const [];
  final pieces = <String>[];
  for (final match in _wordRun.allMatches(text)) {
    final token = match[0]!;
    if (!_spacelessScript.hasMatch(token)) {
      pieces.add(token);
      continue;
    }
    _splitSpaceless(token, pieces);
  }
  return pieces.isEmpty ? [text] : pieces;
}

void _splitSpaceless(String token, List<String> out) {
  final groupSize = _thai.hasMatch(token) ? 3 : 2;
  final buffer = StringBuffer();
  var count = 0;
  var inSpaceless = false;
  var hasContent = false;

  void flush() {
    if (buffer.isEmpty) return;
    out.add(buffer.toString());
    buffer.clear();
    count = 0;
    hasContent = false;
  }

  for (final grapheme in token.characters) {
    final spaceless = _spacelessScript.hasMatch(grapheme);
    if (grapheme == '\u0E33' || (!spaceless && _attachToPrevious.hasMatch(grapheme) && !_opening.hasMatch(grapheme))) {
      if (buffer.isNotEmpty) {
        buffer.write(grapheme);
      } else if (out.isNotEmpty) {
        out[out.length - 1] += grapheme;
      } else {
        buffer.write(grapheme);
      }
      continue;
    }
    if (!spaceless && _opening.hasMatch(grapheme)) {
      if (grapheme.trim().isEmpty) {
        if (buffer.isNotEmpty) {
          buffer.write(grapheme);
        } else if (out.isNotEmpty) {
          out[out.length - 1] += grapheme;
        } else {
          buffer.write(grapheme);
        }
      } else {
        if (hasContent && inSpaceless) flush();
        buffer.write(grapheme);
      }
      continue;
    }
    if (spaceless) {
      if (hasContent && !inSpaceless) flush();
      inSpaceless = true;
      hasContent = true;
      buffer.write(grapheme);
      count++;
      if (count >= groupSize) flush();
    } else {
      if (hasContent && inSpaceless) flush();
      inSpaceless = false;
      hasContent = true;
      buffer.write(grapheme);
    }
  }
  flush();
}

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
    this.waiting = false,
    this.revealIndex = -1,
    this.revealedCharacters,
    this.actions = const [],
  });

  final String label;
  final Language language;
  final List<String> lines;

  /// Shown while there are no lines and nothing is waiting.
  final String hint;
  final Color background;
  final Color foreground;
  final Color? border;
  final double fontSize;
  final FontWeight? fontWeight;

  /// Shows one quiet "…" line below the lines while a sentence is spoken or being translated.
  final bool waiting;

  /// Index in [lines] of the sentence currently being revealed, or -1 if all are shown in full.
  final int revealIndex;

  /// How many UTF-16 code units of `lines[revealIndex]` are visible; the rest are laid out transparently.
  final int? revealedCharacters;
  final List<Widget> actions;

  @override
  State<TextBox> createState() => _TextBoxState();
}

class _TextBoxState extends State<TextBox> {
  final _scroll = ScrollController();

  /// What the reader scrolled back in. It stands still while new lines arrive.
  ({List<String> lines, bool waiting})? _reading;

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
    if (widget.lines.isEmpty && !widget.waiting) _reading = null;
  }

  void _onScroll() {
    // The list is reversed: zero is the newest line.
    final back = _scroll.offset > 24;
    if (back == (_reading != null)) return;
    setState(() => _reading = back ? (lines: widget.lines, waiting: widget.waiting) : null);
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
    final waiting = _reading?.waiting ?? widget.waiting;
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
            child: lines.isEmpty && !waiting
                ? SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                    child: Text(
                      widget.hint,
                      style: TextStyle(color: quiet, fontSize: widget.fontSize.clamp(0, 24), height: 1.35),
                    ),
                  )
                : Stack(
                    children: [
                      Align(alignment: Alignment.topCenter, child: _list(lines, waiting)),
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

  Widget _list(List<String> lines, bool waiting) {
    final count = lines.length + (waiting ? 1 : 0);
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
          final isWaiting = waiting && i == 0;
          final lineIndex = waiting ? lines.length - i : lines.length - 1 - i;
          final isNewest = !isWaiting && lineIndex == lines.length - 1;
          final style = TextStyle(
            // The newest line stands out; older lines and the waiting mark stay quiet.
            color: widget.foreground.withValues(alpha: isNewest ? 1 : 0.72),
            fontSize: widget.fontSize,
            fontWeight: widget.fontWeight,
            height: 1.35,
          );
          return Padding(
            padding: EdgeInsets.only(top: i == count - 1 ? 0 : widget.fontSize * 0.45),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: isWaiting ? Text('…', style: style) : _line(lines[lineIndex], lineIndex, style),
            ),
          );
        },
      ),
    );
  }

  Widget _line(String text, int index, TextStyle style) {
    final visible = index == widget.revealIndex ? widget.revealedCharacters : null;
    if (visible == null || visible >= text.length) return Text(text, style: style);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text.substring(0, visible)),
          TextSpan(
            text: text.substring(visible),
            style: const TextStyle(color: Colors.transparent),
          ),
        ],
      ),
      style: style,
    );
  }
}
