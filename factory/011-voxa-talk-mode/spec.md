# Spec 011: Talk mode (hands-free voice conversation)

Flutter factory, UI job, not a release job. Refs: `docs/voxa-spec.md`, `mobile/DESIGN_SYSTEM.md` (§6 motion, §7 MicButton/VoiceStatusPanel/AppToast/StateView, §9), jobs 005 (voice), 006 (stream), 008 (usage), 010 (consent, store text).

## User story
As a user I open Talk from a chat, speak, hear the reply read aloud sentence by sentence as it streams, and speak again, without touching the screen, so I can have a conversation while my hands are busy. Everything is saved in the chat as usual.

## Findings that shape the design
- **Backend: no change.** Text only goes up; same `POST /conversations/{id}/chat/stream`, `clientMessageId`, consent gate, daily limit and `TOO_MANY_STREAMS`. Latest Flyway migration on main is V10 and stays untouched.
- **A client disconnect stores nothing and gives the chat unit back** (`ChatStreamService`, AC6 of job 006). So cancelling the stream on barge-in would lose the reply. Decision below: barge-in stops the voice, not the stream.
- Speech stays on the phone's speech service (`SpeechInput`/`SpeechOutput` interfaces from job 005). No new permission, package or provider call.

## Decisions
**D1 State machine** (`TalkViewModel`, Riverpod `Notifier` per conversation, new `TalkPhase` enum; one `int _turn` generation token, bumped on every transition that cancels work; every async continuation checks `ref.mounted` and its token):

| State | Entered from | Leaves on |
|---|---|---|
| `checking` (permission, recognizer, TTS, consent, quota) | open | ok -> `listening`; else -> `unavailable` / `rationale` / `limit` |
| `listening` (mic open, live partials) | `checking`, `speaking` (tap), `interrupted` (tap/Resume), end of a turn | final text -> `thinking`; noSpeech -> silence rule (D4); Stop -> exit |
| `thinking` (sent, no reply text yet) | `listening` | first delta -> `speaking`; failure -> `error`; daily limit -> `limit` |
| `speaking` (stream arriving and/or TTS queue draining) | `thinking` | stream done and queue empty -> `listening`; tap -> `interrupted` path (D3); failure -> `error` |
| `error` (offline, provider busy, stream cut, too many streams) | any | Retry -> resend same text and `clientMessageId`; Back to chat |
| `limit` (daily limit or 0 turns left) | `checking`, `thinking` | Back to chat only |
| `unavailable` / `rationale` | `checking` | handled in AC13; no loop |

Cancels: leaving the route, Stop, app background (`AppLifecycleState.paused`/`inactive`), a revoked permission, or any `error`/`limit` stops the mic (`cancel()`), TTS (`stop()`), and cancels the TTS queue. None of these cancels the server stream except leaving the route, which cancels it like the chat does today (nothing stored, unit refunded). The mic is never open while TTS speaks (existing job 005 invariant), which is also why speak-to-interrupt is out (D3).

**D2 Sentence-by-sentence TTS.** A pure `SentenceSegmenter` (domain, no Flutter imports) takes appended deltas and emits sentences: boundary = `. ! ? …` or newline followed by whitespace/end; minimum 24 chars (shorter text joins the next sentence); a run over 220 chars without a boundary is cut at the last `, ; :` or space; no split inside `3.5`, `e.g.`, `Dr.`, a URL or a decimal. At stream end the remainder is flushed. Each sentence goes through `speakableText` and is spoken with `SpeechOutput.speak` one at a time (a FIFO of at most 8 pending sentences; beyond that the text only shows). The queue is driven by the reply text the chat model already exposes (`ChatViewModel.replyText`), diffed by length, not by a second stream. The first sentence starts speaking as soon as it is complete, while the stream continues.

**D3 Barge-in = tap to interrupt (required).** Tapping the Talk body while `speaking` or `thinking`: bump `_turn`, `SpeechOutput.stop()`, clear the queue, drop any not-yet-spoken sentences, go straight to `listening`. The **stream is not cancelled**: it finishes silently so the server stores the full reply exactly like a normal turn, and it frees the one reply slot. The next utterance is sent only after that turn ends (`send()` awaited or the pending list empty; max wait is the 120 s server deadline, with a "Finishing the last reply" state line while it waits). The Talk view shows the text that was spoken in full on screen (reply text keeps filling in), and the chat shows the stored full reply afterwards. If the stream then fails, the chat shows the existing interrupted/Retry entry. **Speak-to-interrupt is out of scope**: it needs the mic open during TTS, and without acoustic echo cancellation the recognizer would hear Voxa's own voice and interrupt itself (job 005 closed the mic while speaking for this reason). Revisit only with a verified AEC audio path.

**D4 Loop limits and abuse.** A turn is sent only if the final transcript passes `MessageRules.canSend` after trim and has at least 2 words or 3 letters; empty, noise or whitespace transcripts never reach the API. Silence: `noSpeech`/empty result restarts listening once; a second consecutive empty result exits to the chat with an info toast ("Talk ended, I did not hear anything"). Hard cap: 20 turns per Talk session, then exit with a toast. Minimum 1 s between the end of a reply and the next mic open (no tight loops on a recognizer that returns instantly). One turn in flight (the existing `awaitingReply` rule); `TOO_MANY_STREAMS` is shown as `error` with the server's Retry-After, never auto-retried. No automatic retry of any send. Quota: `UsageViewModel.refresh()` after each turn; remaining = `limit - used`; at 5 or fewer show "N turns left"; at 0, or a `DAILY_LIMIT_REACHED` reply, go to `limit` with the existing message and reset time (reuse the chat's strings/formatter).

**D5 Coexistence.** While Talk is open, `VoiceViewModel` must not read replies aloud or listen (it is gated by a `talkActiveProvider` or by the route being on top), so nothing speaks twice. Talk does not change the stored read-aloud preference. Entry: an app-bar action on the Assistant screen (outlined icon, label "Talk", 48dp), new route under the chat in `AppRoutes`; the consent redirect that guards the chat guards it too (a direct open without consent goes to `/ai-consent`). Talk is hidden for a conversation still loading.

**D6 Haptics and a11y.** `HapticFeedback.lightImpact` on each phase change (the platform call is silent when the system disables haptics). Each phase announces text via `SemanticsService` (polite; errors assertive). Pulse/animation uses `AppMotion.reduced`.

## Acceptance criteria
1. A "Talk" action on the Assistant app bar opens the full-screen Talk view; Back and a visible "Back to chat" control return with the chat showing every turn.
2. Opening Talk runs `checking`, then opens the mic without a further tap; the live transcript shows partials (max 4 lines, then scrolls, per DESIGN_SYSTEM §4).
3. A final transcript is sent through `ChatViewModel.send` (same endpoint, a fresh `clientMessageId` per turn). The stored conversation is identical to a typed exchange.
4. The reply text streams into the view while sentences are spoken in order; the first sentence starts before the stream ends (fake stream test).
5. After the reply is done and the last sentence has been spoken, the mic opens again after at least 1 s.
6. `SentenceSegmenter` unit tests: abbreviations, decimals, URLs, ellipsis, a 300-char run with no punctuation, a 5-char sentence joining the next, Markdown markers, the remainder flushed at end, no sentence lost or duplicated for any split of deltas (property-style test over random chunkings).
7. Tap during `speaking` or `thinking` stops speech within one frame, clears the queue, and opens the mic; the stream is not cancelled; the full reply is stored; the next send waits for the turn to end. Race tests (fakes): tap exactly as the last sentence ends; tap while a `speak()` future completes; tap twice; tap during `checking`; stream done arriving after the tap; failure arriving after the tap.
8. No sentence is spoken after a barge-in, Stop, background or exit (queue and `_turn` token test), and no late callback after dispose throws.
9. Empty, noise or 1-letter transcripts never call the API. Two empty results in a row exit to the chat with a toast. After 20 turns the session ends with a toast. A fake recognizer that returns instantly sends at most one mic open per second.
10. Daily quota: "N turns left" shows at 5 or fewer; at 0 or on `DAILY_LIMIT_REACHED` the loop stops and the existing limit message with reset time shows; no turn is sent at 0. Usage is refreshed after each turn.
11. Errors (offline, `AI_PROVIDER_BUSY`, `TOO_MANY_STREAMS`, stream cut) stop the loop, show one line plus Retry (same text, same `clientMessageId`) and Back to chat; Retry never duplicates a stored turn.
12. Stop (one large control, at least 56dp) ends the loop, cancels mic and TTS, and returns to the chat. Leaving by any route, backgrounding, or a revoked permission does the same.
13. Fallbacks, never a dead end: mic permission denied shows the existing rationale dialog, then Settings when permanently denied; no recognizer or no TTS engine shows an explanation with "Back to chat" and "Type instead" (focuses the composer); speech works but TTS is missing: Talk is not offered, reply is text only.
14. With Talk open, the chat's `VoiceViewModel` neither speaks nor listens; the stored read-aloud preference is unchanged afterwards.
15. Each phase (listening, thinking, speaking, interrupted/finishing, error, limit, unavailable) shows an icon and a text line, announces itself, and fires one light haptic per change (verified via a mocked `SystemChannels.platform`); reduced motion removes the pulse.
16. Rebuild scope: transcript partials and reply deltas rebuild only the transcript/reply widgets (`select` or a `ValueListenable`), not the controls or the app bar. Widget test counts builds over 200 partials/deltas and asserts the control subtree builds a constant number of times.
17. Log capture: extend `app_log_capture_test.dart` to a full Talk loop through the real Dio stack with fake STT/TTS. Sentinels in the transcript, the streamed reply, and the error body appear in no log sink, no `toString`, no exception text. Negative control: a deliberately logging variant must fail the test. Includes the barge-in and error paths.
18. Layout: the Talk view uses only design tokens and existing widgets (`AppButton`, `StateView`, `AppToast`, `MicButton` visuals); no new hard-coded colors; touch targets at least 48dp; no overflow at 320/1280 dp and 1.0/2.0 text, light and dark (widget tests).
19. No new permission, manifest or Info.plist change. Store wording: the privacy policy and store listing already say speech goes to the phone's speech service; confirm no sentence is false for Talk (a hands-free loop). If a line changes, `docs/privacy-policy.md`, `docs/store-listing.md` and the in-app policy text change together and the shared-phrase test passes.
20. `flutter analyze` and `flutter test` pass; backend untouched (diff shows no `backend/` change).

## Test strategy
- Domain: `SentenceSegmenter` (AC6). View model: `TalkViewModel` with `FakeSpeechInput`, `FakeSpeechOutput` (controllable `speak` completers), and a fake chat stream (controllable deltas, done, failure) plus fake clock (`fake_async`) for the 1 s gap, silence rule and 20-turn cap; state-machine table test covering every cell of D1 and every cancel race in AC7/8.
- Widget tests per phase, rebuild counts (AC16), the entry action, fallbacks, and text scale/theme matrix (AC18).
- Log capture (AC17), reusing `helpers/capture_errors.dart` and the stub-server style of `app_log_capture_test.dart`.
- Visual loop (visual-review.md §3A): run the app with the dev fake AI stack and an injected fake STT/TTS (dev entry or debug flag, never in release), capture real screenshots, independent reviewer-ui inspection, max 4 iterations. reviewer-ui threshold 85.

## Required screenshots (evidence/, light, dark, dark at 200% text each)
1 listening with live transcript; 2 thinking; 3 speaking with streaming reply text; 4 finishing last reply after barge-in; 5 error with Retry; 6 low quota ("N turns left"); 7 limit reached with reset time; 8 unavailable fallback (no recognizer); 9 permission rationale/permanently denied; 10 the Assistant app bar with the Talk action; 11 reduced-motion listening. Compact (320) and fold widths for at least shot 3.

## Out of scope
Speak-to-interrupt (D3); wake word; background or lock-screen listening; foreground service; Bluetooth headset routing; voice or speed pickers; per-sentence highlight in the text; audio upload or server-side STT/TTS; image requests inside Talk (an image intent shows the normal chat behaviour after exit); new backend endpoints; editing `DESIGN_SYSTEM.md`.

## Notes for the builder
- Do not edit `DESIGN_SYSTEM.md`. Put proposals in `build.md` (candidates: a Talk status orb/pulse component, a "turns left" chip, a large Stop control, the phase icon set).
- Do not restate store policy in code comments; follow `knowledge/security.md` logging rules (no content, no `toString` with text).
- Preflight on every resume: Docker stack and emulator up.

## UNVERIFIED on this setup (owner checklist, real device)
- [ ] Audible, natural sentence-by-sentence TTS on Android and iOS, no gaps or clipping between sentences
- [ ] Tap barge-in feels instant; no stale speech after it
- [ ] No echo or self-hearing at the 1 s hand-off from TTS to mic (speaker and earpiece, with and without headphones)
- [ ] Recognizer behaviour after repeated sessions (on-device and cloud recognizers; offline message)
- [ ] Phone call, notification, or another audio app interrupting a loop; Talk stops cleanly
- [ ] Haptics on a physical device; battery and heat over a 10 minute session
