// SPDX-License-Identifier: GPL-3.0-or-later

class Sentence {
  Sentence(this.text);

  final String text;

  /// Null until it is translated.
  String? translation;

  /// The translation of its last draft, to show until then.
  String provisional = '';
}

/// Turns the speech engine's events into finished sentences and the one still being spoken.
class Transcript {
  final List<Sentence> sentences = [];

  /// Final words of a sentence that has not ended yet.
  String _current = '';

  /// Words that may still change.
  String _open = '';
  bool _ended = false;

  /// The sentence being spoken, as heard so far.
  String get draft => _current + _open;

  bool get isEmpty => sentences.isEmpty && draft.trim().isEmpty;

  /// Some languages write sentences without a mark at the end. Translate those in pieces, so none grows forever.
  static const _longestSentence = 400;

  /// Returns the sentences that these events finished.
  List<Sentence> add(List<dynamic> events, {bool last = false}) {
    final before = sentences.length;
    for (final event in events.cast<Map<String, dynamic>>()) {
      switch (event['type']) {
        case 'commit':
          _open = '';
          for (final word in _words(event['words'])) {
            _current += _spaced(_current, word);
            if (_endsSentence(word.text) || _current.length >= _longestSentence) _finish();
          }
        case 'partial':
          var open = '';
          for (final word in [..._words(event['open']), ..._words(event['tail'])]) {
            open += _spaced(_current + open, word);
          }
          _open = open;
        case 'eou':
          _ended = (event['p'] as num) > 0.5;
      }
    }
    if (last) {
      _current += _open;
      _open = '';
    }
    if (last || (_ended && _open.trim().isEmpty)) _finish();
    return sentences.sublist(before);
  }

  void clear() {
    sentences.clear();
    _current = _open = '';
    _ended = false;
  }

  void _finish() {
    final text = _current.trim();
    _current = '';
    _ended = false;
    if (text.isNotEmpty) sentences.add(Sentence(text));
  }

  static Iterable<({String text, bool join})> _words(dynamic words) => (words as List? ?? const [])
      .cast<Map<String, dynamic>>()
      .map((w) => (text: w['text'] as String, join: w['join'] == true));

  static String _spaced(String before, ({String text, bool join}) word) =>
      before.isEmpty || word.join ? word.text : ' ${word.text}';

  /// Three dots mean that the speaker paused and will go on.
  static bool _endsSentence(String word) {
    final text = word.replaceFirst(RegExp(r'''["'”’»)\]]+$'''), '');
    return RegExp(r'[.!?。！？؟।۔။።]$').hasMatch(text) && !text.endsWith('..');
  }
}

/// Persian and Arabic digits as 0-9. The translation models misread them.
String withWesternDigits(String text) => text.replaceAllMapped(RegExp('[۰-۹٠-٩]'), (match) {
  final code = match[0]!.codeUnitAt(0);
  return '${code - (code >= 0x6F0 ? 0x6F0 : 0x660)}';
});
