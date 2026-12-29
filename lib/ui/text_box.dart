// SPDX-License-Identifier: GPL-3.0-or-later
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
    this.actions = const [],
  });

  final String label;
  final Language language;
  final List<String> lines;

  /// Shown while there are no lines.
  final String hint;
  final Color background;
  final Color foreground;
  final Color? border;
  final double fontSize;
  final FontWeight? fontWeight;
  final List<Widget> actions;

  @override
  State<TextBox> createState() => _TextBoxState();
}

class _TextBoxState extends State<TextBox> {
  final _scroll = ScrollController();

  /// What the reader scrolled back in. It stands still while new lines arrive.
  List<String>? _reading;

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
    if (widget.lines.isEmpty) _reading = null;
  }

  void _onScroll() {
    // The list is reversed: zero is the newest line.
    final back = _scroll.offset > 24;
    if (back == (_reading != null)) return;
    setState(() => _reading = back ? widget.lines : null);
  }

  void _showNewest() {
    setState(() => _reading = null);
    _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = widget.foreground.withValues(alpha: 0.72);
    final lines = _reading ?? widget.lines;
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
            child: lines.isEmpty
                ? SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                    child: Text(
                      widget.hint,
                      style: TextStyle(color: quiet, fontSize: widget.fontSize.clamp(0, 24), height: 1.35),
                    ),
                  )
                : Stack(
                    children: [
                      Align(alignment: Alignment.topCenter, child: _list(lines)),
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

  Widget _list(List<String> lines) => Directionality(
    textDirection: widget.language.isRightToLeft ? TextDirection.rtl : TextDirection.ltr,
    // Shrinks, so the first lines start at the top; reversed, so the newest stays in view after that.
    child: ListView.builder(
      controller: _scroll,
      reverse: true,
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      itemCount: lines.length,
      itemBuilder: (context, i) => Padding(
        padding: EdgeInsets.only(top: i == lines.length - 1 ? 0 : widget.fontSize * 0.45),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            lines[lines.length - 1 - i],
            style: TextStyle(
              // The newest line stands out.
              color: widget.foreground.withValues(alpha: i == 0 ? 1 : 0.72),
              fontSize: widget.fontSize,
              fontWeight: widget.fontWeight,
              height: 1.35,
            ),
          ),
        ),
      ),
    ),
  );
}
