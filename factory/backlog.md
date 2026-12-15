# Factory Backlog

Queue of features waiting for `/factory next` / `/flutter-factory next`. Each processes the first unchecked item under **Backlog Items**. Improve items are run with `/improve` and live in their own section, so `next` never picks them.

## Backlog Items

  - Carry forward to the release job: factory/009-voxa-polish/decision.md "Carry-forward to release job 010". Done in stage 9: factory/008-voxa-usage/decision.md, factory/007-voxa-images/decision.md and factory/006-voxa-streaming/decision.md (shared timer-thread lock, countdown contrast, caret at 200%, DESIGN_SYSTEM.md proposal awaiting the owner). Earlier: the carry-forward lists in factory/004-voxa-chat/decision.md and factory/005-voxa-voice/decision.md. Items still open from earlier jobs: factory/002-voxa-auth/decision.md "Carry-forward to next job" and the follow-ups in factory/improvements/2026-12-06-output-files-log-capture/decision.md:
    - in-memory secure-storage token cache
    - the stale-session TOKEN_INVALID race
    - the mobile log-capture test through `debugPrint`, with error paths and a negative control
    - the unexplained device-log line
    - Postgres `log_error_verbosity=terse`
- Follow-ups after the first release: factory/010-voxa-release/decision.md "Follow-ups after release" and "Owner actions before store submission".
- Follow-ups after the animated splash: factory/012-voxa-splash-animation/decision.md (iOS launch screen on a Mac, Android < 12, real-phone frame timing).
- Follow-ups after Talk mode: factory/011-voxa-talk-mode/decision.md (owner real-phone checklist; privacy-policy "mic button or Talk" wording in docs/privacy-policy.md and the backend policy page together).

## Improve Queue (`/improve`)

- [ ] improve: google play target sdk rule — `/improve google play target sdk`:
  - Confirm the current Play target API requirement from Google's official Play Console Help / developer policy page (cite the URL).
  - Update knowledge/store-google-play.md with the source and verified date; it still says API 34.
  - Check that the mobile targetSdk matches.
  - It's a single sourced rule: record "eval skipped: single sourced rule, no eval tasks yet" in eval.md.
  - The job 002 store review (factory/002-voxa-auth/round-1/review-store-compliance.md) also flagged these for re-verification with official sources:
    - Play account-deletion policy, including the web deletion link (store-google-play.md:61-66)
    - Apple 5.1.1(v) account deletion (store-app-store.md:50-55)
    - Apple 4.8 Sign in with Apple wording (store-app-store.md:111-116)
    - the unsourced Play "standard sign-in options" rule (store-google-play.md:115-120): source it or delete it
    - the "sign-in only when core" rules (store-app-store.md:118-123, store-google-play.md:122-127)
    - min API "21" → "Flutter SDK default (24)" (store-google-play.md:18-23)
    - add: iOS deployment target ≥ the Flutter minimum (15.0), and Apple's minimum Xcode/SDK for uploads
    - Play upload-key signing
    - privacy manifest / privacy policy / Data safety / App Privacy rules

## Completed

- [x] 012-voxa-splash-animation — animated splash "spoken ink" (APPROVE round 1, squash-merged 2026-12-15)
- [x] 011-voxa-talk-mode — Talk mode: hands-free voice conversation (APPROVE round 2, squash-merged 2026-12-15)
- [x] 010-voxa-release — Voxa first release: AI consent, content reports, store readiness (APPROVE round 2, squash-merged and tagged release-2026-12-14)
- [x] 009-voxa-polish — Voxa stage 9: tests, CI, README, polish, login-lockout hardening (APPROVE round 2, squash-merged 2026-12-13)
- [x] 008-voxa-usage — Voxa stage 8: usage limits, Profile, login throttling, account deletion (APPROVE round 2, squash-merged 2026-12-09)
- [x] 007-voxa-images — Voxa stage 7: image generation, /assist routing, Gallery (APPROVE round 2, squash-merged 2026-12-09)
- [x] 006-voxa-streaming — Voxa stage 6: streaming chat via SSE (APPROVE round 1, squash-merged 2026-12-08)
- [x] 001-voxa-scaffold — Voxa stage 1: scaffold + health check (APPROVE, merged 2026-12-05)
- [x] 004-voxa-chat — Voxa stage 4: Gemini chat (APPROVE round 2, squash-merged 2026-12-07)
- [x] 005-voxa-voice — Voxa stage 5: voice input + TTS (APPROVE round 2, squash-merged 2026-12-07)
- [x] 003-voxa-conversations — Voxa stage 3: conversations + Home + design foundation (APPROVE round 1, merged 2026-12-07)
- [x] 002-voxa-auth — Voxa stage 2: authentication (APPROVE after 2 rounds, merged 2026-12-06)
- [x] improve 2026-12-06-output-files-log-capture — agent output contract + real-stack log-capture tests (ADOPT, eval skipped: no eval tasks yet)
