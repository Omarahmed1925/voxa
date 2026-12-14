/// Why the user reports an AI reply or image (`ReportRequest.reason`).
enum ReportReason {
  offensive('OFFENSIVE', 'Offensive or hateful'),
  sexual('SEXUAL', 'Sexual content'),
  violent('VIOLENT', 'Violent or dangerous'),
  misleading('MISLEADING', 'False or misleading'),
  other('OTHER', 'Something else');

  const ReportReason(this.wire, this.label);

  /// The server's enum name.
  final String wire;

  /// What the reason sheet shows.
  final String label;
}

/// What is reported: an assistant message (text or image, by its message id)
/// or a Gallery image (by its image id).
sealed class ReportTarget {
  const ReportTarget(this.id);
  final String id;
}

class ReportedMessage extends ReportTarget {
  const ReportedMessage(super.id, {this.isImage = false});

  /// The message is an image: the sheet says "image", not "reply".
  final bool isImage;
}

class ReportedImage extends ReportTarget {
  const ReportedImage(super.id);
}

/// A report reached the server. [alreadyReported]: this user had reported
/// the same item before (the server kept the first report).
class ReportOutcome {
  const ReportOutcome({required this.alreadyReported});
  final bool alreadyReported;
}
