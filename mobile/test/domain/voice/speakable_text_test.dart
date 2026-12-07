import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/domain/voice/speakable_text.dart';

void main() {
  test('drops Markdown markers and collapses whitespace', () {
    expect(
      speakableText('# Title\n\n**Bold**, _it_ and `code`\n> quote'),
      'Title Bold , it and code quote',
    );
  });

  test('short text is unchanged', () {
    expect(speakableText('Hello there.'), 'Hello there.');
  });

  test('long text is cut at a word boundary within the limit', () {
    final long = List.filled(1000, 'word').join(' ');
    final spoken = speakableText(long);
    expect(spoken.length, lessThanOrEqualTo(speechMaxLength));
    expect(spoken.endsWith('word'), isTrue);
    expect(speakableText('abcdefghij', maxLength: 4), 'abcd');
  });
}
