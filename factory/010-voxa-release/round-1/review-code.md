VERDICT: PASS

Scope: full diff df780eb..HEAD. I read the 010 production changes (report, consent, legal, ChatService/ChatStreamWorkers, mobile report/consent/router) and spot-checked earlier production code for anti-patterns. I found no release blockers. The consent gate is a single interceptor. All five AI routes are pinned by `theGatedRoutesArePinned`. Every context build (chat, stream, assist, image) goes through `ChatService.prepare`, so the reported-reply filter covers all of them. Report idempotency and the hourly cap are serialised by the user-row lock. Report tests cover the cross-user, duplicate, cap and cascade cases, with a log-sentinel negative control. UI checklist greps on the 010 diff are clean: no showSnackBar, no page spinner, no raw Duration or Curves, material_ui imports only.

### Findings (all non-blocking)

**MEDIUM: a release build without `--dart-define` silently ships the dev URL**
- `mobile/lib/core/config/app_config.dart:11-21`: `apiBaseUrl` defaults to `http://10.0.2.2:8080`, and `privacyPolicyUrl` is derived from it. The only safeguard is the `docs/release.md:39` step. A forgotten define gives a store build that cannot connect and whose privacy link is dead.
- Fix: fail fast in release mode (`kReleaseMode && !apiBaseUrl.startsWith('https://')` gives an assert or error at startup), or add a check in `tool/check_manifest.dart` or CI.

**LOW: the client and server count the note length differently**
- `mobile/lib/presentation/report/report_sheet.dart:175` uses `maxLength: 500`, which counts grapheme clusters. The server's `ReportRequest` uses `@CodePointLength(max = 500)`, which counts code points. A note full of emoji can pass the client and get a 400 back. `_message` (`report_sheet.dart:103-110`) then maps VALIDATION_ERROR to "Check your connection", which is wrong.
- Fix: map `validationError` to a "note too long or invalid" message, and/or enforce the code-point limit with an input formatter.

**LOW: a doc comment is attached to the wrong method**
- `mobile/lib/presentation/providers/chat_view_model.dart:335-338`: `markReported` was inserted between `discard`'s doc comment and `discard`. `markReported` now carries "Drops a failed message…" and `discard` has no doc comment.
- Fix: move the line back above `discard` (line 349).

**LOW: the AI_CONSENT_REQUIRED comment does not match what happens**
- `chat_view_model.dart:487-491` says "the message stays below with Retry meanwhile". In fact the router redirect replaces the `/chat/` route with the consent screen (`app_router.dart:39-41`). After the user agrees, `pushReplacement(next)` rebuilds the chat, and the failed pending turn is lost.
- Fix: correct the comment, or keep the chat under the consent screen (push instead of redirect) if the Retry is meant to survive.

**LOW: consent can be saved on the server but not reflected in the app**
- `mobile/lib/presentation/providers/ai_consent_view_model.dart:24`: if the provider is disposed mid-request, it returns `result.hasValue` without calling `setAuthenticated`. The server has recorded consent, but the app still has `aiConsent=false` until the next `/me`. The cost is one extra prompt; the server call is idempotent.
- Fix: update the auth state before the `ref.mounted` check, or return `false` in that case.

**LOW: dead or stale code**
- `backend/.../message/ChatService.java:302-304`: the 2-arg `contextWindow` overload is only used by `ChatServiceTest`. Fold it into the 3-arg form.
- `backend/.../db/migration/V10__reports_and_ai_consent.sql:37` says "Idempotency (ON CONFLICT)", but `ReportService.report` uses a lock plus SELECT, not ON CONFLICT. V10 is forward-only, so only note this in `ReportService`'s Javadoc.
- `backend/.../legal/PrivacyPolicyPageController.java:27,31`: an instance method `page()` and a static method `page(String,int)` share the same name. Rename the static one `render`, as is done for `AccountDeletionPageController` if applicable.

**LOW: `CancelAllFuture` does not report what the task did**
- `backend/.../message/ChatStreamWorkers.java:168-176`: `get()` and `isDone()` reflect only the first timer dispatch, not the task run or a re-dispatch. No caller relies on them today.
- Fix: document that only `cancel` is meaningful, or throw `UnsupportedOperationException` from `get`.

**LOW (design note): deleted conversations leave reports with nothing to review**
- After a conversation is deleted, `content_reports` rows have NULL `message_id` and `image_id` (V10 `ON DELETE SET NULL`). A user can report and then delete, which leaves an OPEN report with no content to review.
- Fix: make sure `docs/store-listing.md` "Moderation" tells the owner to dismiss these, or have the moderation query exclude them.

## Recommendation
The release can proceed. Fix the MEDIUM release-URL guard before the first store build; it costs little and prevents an unusable binary. The LOW items can go in the next job.
