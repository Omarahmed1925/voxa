/// Splits a reply that arrives in pieces (stream deltas) into sentences, so
/// Talk can read the first sentence aloud while the rest is still arriving.
///
/// Pure Dart, no Flutter. The output does not depend on how the text was
/// chunked: a boundary is decided only once the character after it has
/// arrived (or at [flush]). Every non-blank character comes out exactly once,
/// in order; sentences are trimmed.
///
/// Rules (spec 011 D2):
/// - A boundary is `.`, `!`, `?` or `…` (repeats and closing quotes, brackets
///   or Markdown markers after it included) followed by whitespace, or a
///   newline. Not a boundary: `3.5`, `e.g.`, `Dr.`, a single initial (`J.`),
///   a dot inside a URL or file name.
/// - A sentence shorter than [minLength] joins the next one.
/// - A run longer than [maxRun] without a boundary is cut at the last
///   `,` `;` `:` or space within it (hard cut if there is none).
/// - [flush] at the end of the stream returns the remainder.
class SentenceSegmenter {
  SentenceSegmenter({this.minLength = 24, this.maxRun = 220})
    : assert(minLength > 0 && maxRun > minLength);

  final int minLength;
  final int maxRun;

  String _buffer = '';

  static const String _terminators = '.!?…';
  static const String _closers = '"\')]}”’»*_`';
  static const String _softBreaks = ',;:';

  /// Lower-case words that end with a dot without ending a sentence.
  static const Set<String> _abbreviations = {
    'e.g',
    'i.e',
    'eg',
    'ie',
    'dr',
    'mr',
    'mrs',
    'ms',
    'prof',
    'st',
    'vs',
    'jr',
    'sr',
    'no',
    'fig',
    'approx',
    'cf',
    'inc',
    'ltd',
    'co',
    'mt',
  };

  /// Appends [delta] and returns the sentences it completed.
  List<String> add(String delta) {
    if (delta.isEmpty) return const [];
    _buffer += delta;
    return _drain();
  }

  /// The stream ended: returns the sentences left, including the remainder.
  List<String> flush() {
    final out = _drain();
    final rest = _buffer.trim();
    _buffer = '';
    if (rest.isNotEmpty) out.add(rest);
    return out;
  }

  /// Drops everything not returned yet (a new reply, or a barge-in).
  void reset() {
    _buffer = '';
  }

  List<String> _drain() {
    final out = <String>[];
    while (true) {
      final cut = _findCut();
      if (cut == null) break;
      final sentence = _buffer.substring(0, cut).trim();
      _buffer = _buffer.substring(cut);
      if (sentence.isNotEmpty) out.add(sentence);
    }
    return out;
  }

  /// The end index of the first sentence in [_buffer], or `null` when more
  /// text is needed to decide.
  int? _findCut() {
    final text = _buffer;
    final length = text.length;
    var i = 0;
    while (i < length) {
      if (i >= maxRun) return _longRunCut(text);
      final c = text[i];
      if (c == '\n') {
        final end = i + 1;
        if (_longEnough(text, end)) return end;
        i++;
        continue;
      }
      if (!_terminators.contains(c)) {
        i++;
        continue;
      }
      var j = i + 1;
      while (j < length && _terminators.contains(text[j])) {
        j++;
      }
      while (j < length && _closers.contains(text[j])) {
        j++;
      }
      // The character after the punctuation decides: wait for it (at the
      // end of the stream the rest is flushed as one remainder).
      if (j == length) return null;
      if (_isSpace(text[j]) &&
          !(c == '.' && _isAbbreviation(text, i)) &&
          _longEnough(text, j)) {
        return j;
      }
      i = j;
    }
    return null;
  }

  int _longRunCut(String text) {
    for (var k = maxRun; k > 0; k--) {
      if (_softBreaks.contains(text[k - 1])) return k;
    }
    for (var k = maxRun; k > 0; k--) {
      if (_isSpace(text[k - 1]) && text.substring(0, k).trim().isNotEmpty) {
        return k;
      }
    }
    return maxRun;
  }

  bool _longEnough(String text, int end) =>
      text.substring(0, end).trim().length >= minLength;

  /// The word that ends at the dot at [dot] is an abbreviation, a single
  /// initial (the dot is then not a boundary).
  bool _isAbbreviation(String text, int dot) {
    var start = dot;
    while (start > 0 && !_isSpace(text[start - 1])) {
      start--;
    }
    var word = text.substring(start, dot);
    // Opening quotes or brackets before the word do not count.
    word = word.replaceFirst(RegExp('^["\'(\\[{“‘«*_`]+'), '');
    if (word.isEmpty) return false;
    final lower = word.toLowerCase();
    if (_abbreviations.contains(lower)) return true;
    // A single initial: "J. Smith".
    // A dot inside a URL or a decimal is followed by more characters, not
    // whitespace, so it never reaches here; "see https://x.com. Then" ends.
    return word.length == 1 &&
        RegExp(r'^\p{Lu}$', unicode: true).hasMatch(word);
  }

  static bool _isSpace(String c) =>
      c == ' ' || c == '\n' || c == '\t' || c == '\r' || c == ' ';
}
