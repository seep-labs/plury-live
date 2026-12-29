// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The privacy policy, kept in the app so that it can be read offline.
class PrivacyPage extends StatefulWidget {
  const PrivacyPage({super.key});

  @override
  State<PrivacyPage> createState() => _PrivacyPageState();
}

class _PrivacyPageState extends State<PrivacyPage> {
  final _policy = rootBundle.loadString('docs/privacy.md');

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Privacy policy')),
    body: FutureBuilder(
      future: _policy,
      builder: (context, policy) => SelectionArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          children: [
            for (final (:text, :heading, :bullet) in policyBlocks(policy.data ?? ''))
              Padding(
                padding: EdgeInsets.only(top: heading ? 24 : 10, left: bullet ? 12 : 0),
                child: Text(
                  bullet ? '•  $text' : text,
                  style: heading
                      ? Theme.of(context).textTheme.titleMedium
                      : Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.45),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// The headings, paragraphs and bullets of [markdown], as plain text. The title is left out: the page has its own.
List<({String text, bool heading, bool bullet})> policyBlocks(String markdown) {
  final blocks = <({String text, bool heading, bool bullet})>[];
  // A blank line after each heading, then one part per heading, bullet and paragraph.
  final spaced = markdown.replaceAllMapped(RegExp(r'^#.*$', multiLine: true), (m) => '${m[0]}\n');
  for (final part in spaced.split(RegExp(r'\n\s*\n|\n(?=- |#)'))) {
    final joined = part.trim().replaceAll(RegExp(r'\s*\n\s*'), ' ');
    if (joined.isEmpty || joined.startsWith('# ')) continue;
    final marker = RegExp(r'^(#+|-) ').firstMatch(joined);
    final text = joined
        .substring(marker?.end ?? 0)
        .replaceAllMapped(RegExp(r'\[([^\]]+)\]\(([^)]+)\)'), (m) {
          final target = m[2]!.replaceFirst('mailto:', '');
          return target == m[1] ? target : '${m[1]} ($target)';
        })
        .replaceAllMapped(RegExp(r'\*\*(.+?)\*\*|`(.+?)`|<(\S+?)>'), (m) => m[1] ?? m[2] ?? m[3]!);
    blocks.add((text: text, heading: marker?[1]?.startsWith('#') ?? false, bullet: marker?[1] == '-'));
  }
  return blocks;
}
