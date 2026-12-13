/// An email address that wraps at its natural joints: a zero-width space
/// after each `@` and `.` lets a long address break there at large text
/// sizes instead of mid-word ("exampl/e", 008 UI review). For display only:
/// never put the result in a field or send it; screen readers get the raw
/// address (wrap the [Text] in `Semantics(label: email)`).
String breakableEmail(String email) =>
    email.replaceAllMapped(RegExp('[@.]'), (m) => '${m[0]}\u200B');
