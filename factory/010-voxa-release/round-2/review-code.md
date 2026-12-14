VERDICT: PASS

Scope: `git diff 311032e..HEAD` (c461265, 66dca4e, 30cadbb). All round-1 findings are fixed or intentionally deferred:
- MEDIUM release URL guard: `releaseUrlProblem` (pure) checks both URLs. `main.dart` gates it on `kReleaseMode`, and `check_manifest.dart --api-base-url/--privacy-policy-url` reuses the same rule. Negative controls: the emulator default, http, ftp, hostless `https://`, schemeless and empty URLs, plus a single missing flag. With no flags, no URL check runs, which keeps the CLI backward compatible.
- Note length: `CodePointLimitFormatter` plus a counter that counts runes. `MaxLengthEnforcement.none` is safe because graphemes never outnumber code points. VALIDATION_ERROR now maps to `ReportSheet.invalid`. Both behaviours are tested: the 7-code-point family emoji, a paste that is refused, and a 400 that no longer shows the "connection" message.
- Doc comment moved back above `discard`. The AI_CONSENT_REQUIRED comment now matches the redirect behaviour.
- V10 left unedited because of the Flyway checksum. The note moved to the `ReportService` Javadoc along with the SET NULL dismissal. This is correct.
- `PrivacyLink` gives one opener and one toast. The consent screen re-exports `UrlOpener` and `urlOpenerProvider`, so existing imports still work. Profile and Register tests cover the URL being opened, the failure toast, the 48dp target and overflow at 320/1280 x1/x2.
- Back on the consent screen behaves like "Not now". `Navigator.pop` inside the `canPop:false` callback fires again with `didPop=true`, so it does not loop. A test checks that the user lands on Home, the declined toast appears and no consent is recorded.
- UI greps on the lib diff are clean: no showSnackBar, no page spinner, no raw Duration or Curves, `material_ui` only.

### Findings (non-blocking)

**LOW: system back while "Agree" is in flight says "declined" after consent was saved**
- `mobile/lib/presentation/screens/ai_consent_screen.dart:100-103`: the "Not now" button is disabled while `saving.isLoading`, but `onPopInvokedWithResult` is not. The user can press back mid-request. The screen then pops with the "Chat stays off" toast, while the server still records consent, and `onAgree` silently returns because the context is unmounted.
- Fix: `if (!didPop && !saving.isLoading) onNotNow();`, or return early from the callback while saving.

**LOW: the error app reads the theme from above its own MaterialApp**
- `mobile/lib/presentation/screens/release_config_error_app.dart:37`: `Theme.of(context)` uses the widget's own context, which sits above `MaterialApp`. It gets the fallback ThemeData. This works, but the result does not depend on the app's theme. The screen is developer-facing only.
- Fix: wrap the body in a `Builder`, or leave the headline style unset.

**LOW (nit): one test covers the counter's maths but not its rendering**
- `report_sheet.dart:245-262` builds a custom counter with a semantics label. No widget test asserts that `n/500` uses runes. Optional: add one `expect(find.text('7/500'))` after entering the family emoji.

## Recommendation
Approve. The in-flight back case is a small race that can go in the next job.
