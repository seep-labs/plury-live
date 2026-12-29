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
}
