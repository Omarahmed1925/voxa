VERDICT: PASS

### Findings
None blocking. Round-1 LOW (Retry-After only enforced in UI) is fixed.

### Checked (round-2 diff `fa07577..HEAD`)
- Retry-After: `talk_view_model.dart:609-613` arms `_retryWait` from `failed.retryAfterSeconds`; `retry()` returns early while active (`:622`); cancelled on teardown (`:834`). Input is bounded upstream (`error_interceptor.dart:72-90`: 1..60 for busy, 1..90000 for limit codes, header parsed with `int.tryParse` and same bounds), so a hostile server cannot set a negative/overflowing timer. Note: it is a one-shot `Timer`, no periodic work; worst case Retry stays disabled, and "Back to chat" stays available.
- Announcements/notice: `announcementFor` (`talk_screen.dart:173`) now adds `TalkPhase.limit` -> `noticeTitle` -> `AssistantScreen.limitReached` (fixed copy). Other branches are fixed `TalkCopy` strings or `state.failure` (mapped failure message, already announced in round 1). No transcript or reply text reaches the announcement. `TalkNotice` `select` record holds only phase/problem/failure/retryAfter/limitResetsAt/permanentlyDenied/unavailable; no words; record is not logged.
- No `print`/`debugPrint`/`log(` in `lib/presentation/screens/talk/` or `talk_view_model.dart`; no `toString` change.
- Info.plist and rationale wording only; no new permission, package, manifest or backend change.
- Ran `cd mobile && flutter test test/logging`: 11/11 pass (incl. talk_log_capture_test and its negative control).

### Not run by this reviewer
Full `flutter test`, `flutter analyze`, `test/dev`; no device/emulator or iOS run; did not re-verify the new "Retry waits out Retry-After" test independently beyond reading the diff.
