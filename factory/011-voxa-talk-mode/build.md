## Implementation Summary (job 011, Talk mode, round 2)

### Files Changed (mobile + docs; no backend, android/, pubspec, DESIGN_SYSTEM.md change — AC20)
- `lib/domain/voice/sentence_segmenter.dart` - D2 segmenter. `lib/presentation/providers/talk_view_model.dart` - D1/D3/D4 loop (one `_turn` token, FIFO 8, barge-in keeps stream, limits, fallbacks, Retry-After held).
- `lib/presentation/screens/talk/{talk_screen,talk_parts,talk_copy,talk_action}.dart` - view, haptics, announcements, notices, `TalkFadingScroll`.
- `voice_view_model.dart` gated while Talk open; `voice_controls.dart` shared `ListeningRing` + rationale mentions Talk. `assistant_screen.dart` Talk action. Router: nested `/chat/:id/talk`, consent `next`.
- `ios/Runner/Info.plist` - mic purpose string only (no key change). `docs/store-listing.md` - "mic button or Talk". `lib/dev/main_talk_demo.dart` - dev-only.

### Tests (102 new; suite 877 pass)
- `sentence_segmenter_test` 16 (property test). `talk_view_model_test` 39 (races, queue, limits, errors, Retry-After). `talk_log_capture_test` 2 (+ negative control). `app_router_test` +1.
- `talk_screen_test` 44 (entry, Stop, toasts, quota, errors, fallbacks, coexistence, haptics/announcements, rebuild counts, fade/width, 320/1280 x 1.0/2.0 x light/dark).
- Fail-without-fix: drop `_live` in `_spoken`; `watch` not `select` (rebuild 0 vs 200); transcript in `toString`; drop the Retry-After guard — each fails its test.

### Acceptance Criteria Status
- ✓ AC1–AC16, AC18 (see tests above). ✓ AC17 as a separate `test/logging/talk_log_capture_test.dart` (same split as voice/image).
- ✓ AC19 no permission key change; iOS mic purpose string and in-app rationale now name Talk; store listing updated. ✓ AC20 no backend diff.

### UI evidence — `evidence/README.md` (real emulator, real backend + Gemini, scripted STT/TTS)
Review shots: `v3-03-speaking-fold-light.jpg`, `v3-03-speaking-compact320-dark-200.jpg`, `v4-10-assistant-talk-action-dark-200.jpg`, `v4-05-error-dark-200.jpg`, `v4-07-limit-dark.jpg`, `v4-04-finishing-light.jpg`.
Visual iter-1 (f5a8a61): pinned labels + `surface`-token top fade, newest turn only when squeezed, 480dp centered column, shorter hints.

### Round 2 (round-1 reviews)
| Item | Commit | Test | Evidence |
|---|---|---|---|
| Store MEDIUM: `NSMicrophoneUsageDescription` "...while you tap the mic button or while Talk mode is open..." | bc9bbbc | release + check_manifest tests pass | Info.plist diff |
| Store LOW: rationale "...while the mic is on or Talk is open..." | bc9bbbc | voice_controls_test | 09a dialog text |
| Store LOW: privacy policy — NOT changed, see note | - | - | - |
| Talk action icon-only: 48dp, tooltip/label "Talk", `AppSpacing.xs` gap to read aloud | 15f186a | "at 2x text: icon only, 48dp..." | v4-10-*-200 |
| Faint text: hints/messages use `onSurfaceVariant` on `surface` = 6.86:1 light, 8.72:1 dark (AA, `app_palette_contrast_test`) | - | existing | v4-07, v4-04 |
| Error/limit buttons at 200%: `AppButton` minimumSize 48, grows with text | 15f186a | "error buttons >= 48dp and hold labels" | v4-05-error-dark-200 |
| Named tick `TalkViewModel.countdownTick`; `TalkNotice` select; fade `RepaintBoundary` | 15f186a | suite | - |
| `retry()` honours Retry-After (security LOW) | ceb154e | "Retry waits out Retry-After" | - |
| `announcementFor` names error/limit/unavailable/permission; reduced motion static ring | 15f186a | "notices are announced by name"; existing reduced-motion test | 11-* |

Privacy policy note: the Voice section stays true for Talk ("only the text reaches Voxa"). AC19 requires the doc and the served `/privacy` page (backend `PrivacyPolicyPageController`, shared-phrase test) to change together, and AC20 forbids backend changes in this job, so a wording-only "mic button or Talk" is left for an owner/backend follow-up.

### UNVERIFIED (owner checklist on a real phone)
- Audible TTS, sentence handoff, echo into the mic (no AEC); real recognizer over repeated sessions; barge-in feel; calls/notifications; haptics; battery. iOS not run. Emulator speech was scripted.

### DESIGN_SYSTEM.md proposals (not edited)
- Talk status line (outlined phase icon + titleMedium + bodyMedium hint); `ListeningRing` shared; 56dp labelled Stop; "N turns left" line; app-bar text action icon-only above 1.3x; `TalkFadingScroll` top-fade pattern.

### Progress log
- Preflight OK each round (Docker, stack :8080, emulator-5554). One compaction during round 1, resumed at login. Demo account 1 hit 30/day; v3/v4 shots use demo account 2.

### Test output (`dart format --set-exit-if-changed . && flutter analyze --fatal-infos && flutter test`)
```
00:39 +875: .../talk_screen_test.dart: layout (AC18) fits: unavailable and permission at Size(1280.0, 800.0) x1.0
00:39 +876: .../talk_screen_test.dart: layout (AC18) fits: unavailable and permission at Size(1280.0, 800.0) x2.0
00:40 +877: All tests passed!
```
(format: 0 changed; analyze --fatal-infos: no issues)
