/// Prepares a reply for text-to-speech: drops Markdown markers that would be
/// read out as symbols, collapses whitespace, and cuts at a word boundary
/// within [maxLength] (Android `TextToSpeech.getMaxSpeechInputLength()` is
/// 4000 characters per call). Only the spoken copy is shortened; the
/// message on screen is unchanged.
String speakableText(String text, {int maxLength = speechMaxLength}) {
  final plain = text
      .replaceAll(RegExp(r'[*_`#>~|]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (plain.length <= maxLength) return plain;
  final cut = plain.substring(0, maxLength);
  final lastSpace = cut.lastIndexOf(' ');
  return (lastSpace > 0 ? cut.substring(0, lastSpace) : cut).trim();
}

/// Characters per text-to-speech call (Android's documented maximum).
const int speechMaxLength = 4000;
