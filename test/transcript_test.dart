// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:plury_live/transcript.dart';

Map<String, dynamic> words(String type, List<String> words, {List<String> tail = const []}) => type == 'commit'
    ? {
        'type': 'commit',
        'words': [
          for (final w in words) {'text': w},
        ],
      }
    : {
        'type': 'partial',
        'open': [
          for (final w in words) {'text': w},
        ],
        'tail': [
          for (final w in tail) {'text': w},
        ],
      };

void main() {
  test('shows words that may still change, then replaces them', () {
    final t = Transcript();
    t.add([
      words('partial', ['Good'], tail: ['mourning']),
    ]);
    expect(t.draft, 'Good mourning');
    t.add([
      words('partial', ['Good', 'morning,']),
    ]);
    expect(t.draft, 'Good morning,');
    expect(t.sentences, isEmpty);
  });

  test('splits final words into sentences', () {
    final t = Transcript();
    final finished = t.add([
      words('commit', ['Hello.', 'How', 'are', 'you?', 'I']),
      words('partial', ['am']),
    ]);
    expect(finished.map((s) => s.text), ['Hello.', 'How are you?']);
    expect(t.draft, 'I am');
  });

  test('keeps a sentence open after a pause in the middle', () {
    final t = Transcript();
    expect(
      t.add([
        words('commit', ['I', 'think...']),
      ]),
      isEmpty,
    );
    expect(t.draft, 'I think...');
  });

  test('ends a sentence without a mark when the engine hears its end', () {
    final t = Transcript();
    final finished = t.add([
      words('commit', ['bir', 'cümle']),
      words('partial', []),
      {'type': 'eou', 'at': 2.0, 'p': 0.9},
    ]);
    expect(finished.single.text, 'bir cümle');
  });

  test('joins words of languages written without spaces', () {
    final t = Transcript();
    t.add([
      {
        'type': 'commit',
        'words': [
          {'text': '你'},
          {'text': '好', 'join': true},
          {'text': '。', 'join': true},
        ],
      },
    ]);
    expect(t.sentences.single.text, '你好。');
  });

  test('knows the sentence marks of other scripts', () {
    final t = Transcript();
    t.add([
      words('commit', ['حالت', 'چطوره؟', 'خوبم.', 'नमस्ते।', '«آره.»']),
    ]);
    expect(t.sentences, hasLength(4));
  });

  test('stopping finishes the open sentence', () {
    final t = Transcript();
    t.add([
      words('partial', ['See', 'you'], tail: ['soon']),
    ]);
    expect(t.add([], last: true).single.text, 'See you soon');
    expect(t.draft, isEmpty);
  });

  test('writes Persian and Arabic digits as 0-9', () {
    expect(withWesternDigits('ساعت ۸:۳۰ و ٤٥'), 'ساعت 8:30 و 45');
  });

  test('splits a long sentence at the next comma or similar mark once past the limit', () {
    final t = Transcript();
    // Under the limit: commas do not split.
    expect(
      t.add([
        words('commit', ['Short,', 'still', 'going,']),
      ]),
      isEmpty,
    );
    // Push past Transcript.longSentence (120 characters) and end with a comma.
    final padding = List.filled(20, 'words');
    final finished = t.add([
      words('commit', [...padding, 'clause,', 'after']),
    ]);
    expect(finished.single.text, endsWith('clause,'));
    expect(finished.single.text.length, greaterThanOrEqualTo(Transcript.longSentence));
    expect(t.draft, 'after');
  });

  test('splits long sentences at Persian, Arabic, Chinese, Japanese and semicolon marks', () {
    for (final mark in ['،', '，', '、', ';', '؛']) {
      final t = Transcript();
      final filler = List.filled(25, 'word');
      final finished = t.add([
        {
          'type': 'commit',
          'words': [
            for (final w in filler) {'text': w},
            {'text': 'end$mark'},
            {'text': 'next'},
          ],
        },
      ]);
      expect(finished, hasLength(1), reason: 'should split at $mark');
      expect(finished.single.text, endsWith('end$mark'));
      expect(t.draft, 'next');
    }
  });

  test('does not split numbers such as 1,000 in a long sentence', () {
    final t = Transcript();
    final filler = List.filled(25, 'word');
    // Single token 1,000.
    expect(
      t.add([
        words('commit', [...filler, '1,000', 'more']),
      ]),
      isEmpty,
    );
    expect(t.draft, contains('1,000 more'));

    // Multi-token 2 + , (join) + 500 (join).
    expect(
      t.add([
        {
          'type': 'commit',
          'words': [
            {'text': '2'},
            {'text': ',', 'join': true},
            {'text': '500', 'join': true},
            {'text': 'still'},
          ],
        },
      ]),
      isEmpty,
    );
    expect(t.draft, contains('2,500 still'));

    // A clause-ending comma after a number splits after the number, leaving 1,000 intact.
    final finished = t.add([
      words('commit', ['3,000,', 'next']),
    ]);
    expect(finished.single.text, endsWith('3,000,'));
    expect(t.draft, 'next');
  });

  test('finishCommitted finishes committed words only when open words are empty', () {
    final t = Transcript();
    t.add([
      words('commit', ['Hello']),
      words('partial', ['world']),
    ]);
    expect(t.finishCommitted(), isNull);
    expect(t.sentences, isEmpty);
    expect(t.draft, 'Hello world');

    t.add([
      words('commit', ['world']),
    ]);
    final finished = t.finishCommitted();
    expect(finished?.text, 'Hello world');
    expect(t.draft, isEmpty);
  });
}
