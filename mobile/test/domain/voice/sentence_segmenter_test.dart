import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/domain/voice/sentence_segmenter.dart';

/// Spec 011 AC6: sentence splitting of a streamed reply.
List<String> _all(String text, {List<int>? cuts}) {
  final segmenter = SentenceSegmenter();
  final out = <String>[];
  var start = 0;
  for (final cut in [...?cuts, text.length]) {
    out.addAll(segmenter.add(text.substring(start, cut)));
    start = cut;
  }
  return out..addAll(segmenter.flush());
}

String _norm(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

void main() {
  test('splits at . ! ? followed by a space, keeps the punctuation', () {
    expect(
      _all(
        'The weather is calm today. Will it rain this evening? '
        'No, it stays dry all night!',
      ),
      [
        'The weather is calm today.',
        'Will it rain this evening?',
        'No, it stays dry all night!',
      ],
    );
  });

  test('abbreviations and initials do not end a sentence', () {
    expect(
      _all(
        'Ask Dr. Smith about fruit, e.g. apples or pears. '
        'Then call J. Doe and Mrs. Gray in the evening.',
      ),
      [
        'Ask Dr. Smith about fruit, e.g. apples or pears.',
        'Then call J. Doe and Mrs. Gray in the evening.',
      ],
    );
  });

  test('decimals and URLs are never split', () {
    expect(
      _all(
        'The average is 3.5 degrees warmer than in 2019. '
        'Read https://example.com/a.b?c=1 for the details. Done for today.',
      ),
      [
        'The average is 3.5 degrees warmer than in 2019.',
        'Read https://example.com/a.b?c=1 for the details.',
        // A short remainder is still read at the end.
        'Done for today.',
      ],
    );
  });

  test('a URL at the end of a sentence still ends it', () {
    expect(
      _all('All the details are at https://example.com. Then try it out.'),
      ['All the details are at https://example.com.', 'Then try it out.'],
    );
  });

  test('ellipsis: … and ... end a sentence as one boundary', () {
    expect(
      _all(
        'Let me think about that for a moment… The answer is yes. '
        'Or maybe it is something else... Hard to say for sure.',
      ),
      [
        'Let me think about that for a moment…',
        'The answer is yes. Or maybe it is something else...',
        'Hard to say for sure.',
      ],
    );
  });

  test('a sentence under 24 characters joins the next one', () {
    // "Hi. " (5 chars with the space) is too short on its own.
    expect(_all('Sure. Here is the plan for your weekend. Enjoy it.'), [
      'Sure. Here is the plan for your weekend.',
      'Enjoy it.',
    ]);
  });

  test('a 300-character run without punctuation is cut at a space', () {
    final words = List.generate(60, (i) => 'word$i').join(' ');
    expect(words.length, greaterThan(300));
    final out = _all(words);
    expect(out.length, greaterThan(1));
    for (final sentence in out) {
      expect(sentence.length, lessThanOrEqualTo(220));
      expect(sentence, isNot(startsWith(' ')));
    }
    // Cut between words, never inside one.
    expect(out.join(' '), words);
  });

  test('a long run prefers the last comma, semicolon or colon', () {
    final first = '${'a' * 150}, ${'b' * 40}';
    final text = '$first ${'c' * 100}';
    final out = _all(text);
    expect(out.first, '${'a' * 150},');
  });

  test('a 300-character word with no space is hard cut at 220', () {
    final word = 'x' * 300;
    expect(_all(word), ['x' * 220, 'x' * 80]);
  });

  test('Markdown markers after the punctuation stay with the sentence', () {
    expect(
      _all(
        '**This part is important.** And this is the second sentence. '
        '- A list item that is long enough\n- Another list item here',
      ),
      [
        '**This part is important.**',
        'And this is the second sentence.',
        '- A list item that is long enough',
        '- Another list item here',
      ],
    );
  });

  test('a newline ends a sentence; blank lines produce nothing', () {
    expect(_all('First line with enough words\n\n\nSecond line of the text'), [
      'First line with enough words',
      'Second line of the text',
    ]);
  });

  test('the remainder is flushed at the end, and only then', () {
    final segmenter = SentenceSegmenter();
    expect(segmenter.add('An unfinished thought without an end'), isEmpty);
    expect(segmenter.flush(), ['An unfinished thought without an end']);
    expect(segmenter.flush(), isEmpty);
  });

  test('a boundary waits for the next character (3. then 5)', () {
    final segmenter = SentenceSegmenter();
    expect(segmenter.add('The temperature tomorrow is 3.'), isEmpty);
    expect(segmenter.add('5 degrees. '), [
      'The temperature tomorrow is 3.5 degrees.',
    ]);
  });

  test('the first sentence comes out before the stream ends', () {
    final segmenter = SentenceSegmenter();
    expect(segmenter.add('Here is the first full sentence.'), isEmpty);
    expect(segmenter.add(' And then'), ['Here is the first full sentence.']);
  });

  test('reset drops what was not returned', () {
    final segmenter = SentenceSegmenter()..add('Half of a sentence');
    segmenter.reset();
    expect(segmenter.flush(), isEmpty);
  });

  test('property: any chunking gives the same sentences, none lost or '
      'duplicated', () {
    const samples = [
      'Ask Dr. Smith about fruit, e.g. apples. The average is 3.5 degrees '
          'warmer than in 2019! Read https://example.com/a.b?c=1 now… Okay?! '
          '**Bold text here.** Next line\nAnother line that is long enough\n',
      'Short. Tiny. Small. Yes. No. Maybe so, who knows really. End',
      'Hello there, this has no punctuation at all and keeps going on and on '
          'and on without any stop so it must be cut somewhere by the long run '
          'rule because nobody likes waiting for a sentence that never ends in '
          'speech output and so on and so forth until the very end of it all',
    ];
    final random = Random(11);
    for (final text in samples) {
      final whole = _all(text);
      expect(_norm(whole.join(' ')), _norm(text));
      for (var round = 0; round < 200; round++) {
        final cuts = <int>{};
        final count = random.nextInt(text.length ~/ 3 + 1);
        for (var i = 0; i < count; i++) {
          cuts.add(1 + random.nextInt(text.length - 1));
        }
        final chunked = _all(text, cuts: cuts.toList()..sort());
        expect(chunked, whole, reason: 'cuts: ${cuts.toList()..sort()}');
      }
    }
  });
}
