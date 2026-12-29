// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../catalog.dart';
import '../feedback.dart';

/// A short form for problems and wishes. It shows everything that is sent.
class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key, required this.outbox, this.pair, this.kind, this.lastSentence});

  final FeedbackOutbox outbox;
  final LanguagePair? pair;
  final FeedbackKind? kind;

  /// What was said last and its translation. Added only when the user asks for it.
  final String? Function()? lastSentence;

  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<FeedbackPage> {
  final _message = TextEditingController();
  late FeedbackKind? _kind = widget.kind;
  late LanguagePair? _pair = widget.pair;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    unawaited(widget.outbox.sendWaiting());
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  /// A wish has nothing to do with the languages in use.
  LanguagePair? get _sentPair => _kind == FeedbackKind.idea ? null : _pair;

  void _addLastSentence() {
    final sentence = widget.lastSentence?.call();
    if (sentence == null) return;
    final text = _message.text.trimRight();
    _message.text = text.isEmpty ? '$sentence\n' : '$text\n\n$sentence\n';
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final outbox = widget.outbox;
    final arrived = await outbox.send(outbox.write(_kind!, _message.text.trim(), pair: _sentPair));
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          arrived
              ? 'Thank you! Your feedback was sent.'
              : 'Saved on your phone. It will be sent when you open the app with an internet connection.',
        ),
      ),
    );
    if (mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.4);
    return Scaffold(
      appBar: AppBar(title: const Text('Send feedback')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            ListenableBuilder(
              listenable: widget.outbox,
              builder: (context, _) => widget.outbox.waiting == 0 || _sending
                  ? const SizedBox.shrink()
                  : _Waiting(count: widget.outbox.waiting, onDelete: widget.outbox.deleteWaiting),
            ),
            Text('What is it about?', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final kind in FeedbackKind.values)
                  ChoiceChip(
                    label: Text(kind.label),
                    selected: kind == _kind,
                    onSelected: _sending ? null : (_) => setState(() => _kind = kind),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _message,
              enabled: !_sending,
              minLines: 5,
              maxLines: 12,
              maxLength: FeedbackReport.longestMessage,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintMaxLines: 5,
                hintText: switch (_kind) {
                  FeedbackKind.translation => 'What was translated wrongly, and what would be right?',
                  FeedbackKind.speech => 'What did you say, and what did the app write?',
                  FeedbackKind.problem => 'What happened, and what did you expect?',
                  FeedbackKind.idea => 'What should Plury Live be able to do?',
                  null => 'Write in any language.',
                },
              ),
            ),
            if (widget.lastSentence?.call() != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _sending ? null : _addLastSentence,
                  icon: const Icon(Icons.add),
                  label: const Text('Add my last sentence'),
                ),
              ),
            const SizedBox(height: 12),
            Text('Sent with your message', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            if (_sentPair case final pair?)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: InputChip(
                  label: Text('${pair.spoken.name} to ${pair.read.name}'),
                  deleteButtonTooltipMessage: 'Leave out the languages',
                  onDeleted: _sending ? null : () => setState(() => _pair = null),
                ),
              ),
            Text('Plury Live ${widget.outbox.appVersion}\n${widget.outbox.system}', style: quiet),
            const SizedBox(height: 12),
            Text(
              'What you said is sent only if you put it in the message. We don’t ask who you are, so we can’t reply. '
              'Please leave out private details.',
              style: quiet,
            ),
            const SizedBox(height: 24),
            ListenableBuilder(
              listenable: _message,
              builder: (context, _) => FilledButton(
                onPressed: _sending || _kind == null || _message.text.trim().isEmpty ? null : _send,
                child: Text(_sending ? 'Sending…' : 'Send'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Feedback that is still on the phone.
class _Waiting extends StatelessWidget {
  const _Waiting({required this.count, required this.onDelete});

  final int count;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: BoxDecoration(color: colors.surfaceContainerLow, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          Expanded(
            child: Text(
              count == 1
                  ? 'One message is waiting for an internet connection.'
                  : '$count messages are waiting for an internet connection.',
            ),
          ),
          TextButton(onPressed: onDelete, child: const Text('Delete')),
        ],
      ),
    );
  }
}
