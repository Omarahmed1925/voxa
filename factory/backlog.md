# Factory Backlog

Queue of features waiting for `/factory next` / `/flutter-factory next`. Each processes the first unchecked item under **Backlog Items**. Improve items are run with `/improve` and live in their own section, so `next` never picks them.

## Backlog Items

  - Carry forward to the release job: factory/009-voxa-polish/decision.md "Carry-forward to release job 010". Done in stage 9: factory/008-voxa-usage/decision.md, factory/007-voxa-images/decision.md and factory/006-voxa-streaming/decision.md (shared timer-thread lock, countdown contrast, caret at 200%, DESIGN_SYSTEM.md proposal awaiting the owner). Earlier: the carry-forward lists in factory/004-voxa-chat/decision.md and factory/005-voxa-voice/decision.md. Items still open from earlier jobs: factory/002-voxa-auth/decision.md "Carry-forward to next job" and the follow-ups in factory/improvements/2026-12-06-output-files-log-capture/decision.md:
    - in-memory secure-storage token cache
    - the stale-session TOKEN_INVALID race
    - the mobile log-capture test through `debugPrint`, with error paths and a negative control
    - the unexplained device-log line
    - Postgres `log_error_verbosity=terse`
- [ ] **Release job** (`Release: yes`): all reviewers on opus over the full diff since the last `release-*` tag; reviewer-ui threshold ≥ 90.
  - Release blockers to clear: privacy policy, Data safety / App Privacy, iOS privacy manifest, App Review demo account, release signing with an upload key, HTTPS, iOS deployment target 15.0, a fresh release-manifest check, Android auto-backup exclusion for secure storage.
  - From jobs 004–005:
    - an in-app report for AI replies and images (Play AI-content policy) — must ship no later than image generation is enabled in any release build (job 007 store review)
    - privacy-manifest entries for cached_network_image / flutter_cache_manager (job 007)
    - first-use consent naming Gemini (Apple 5.1.2(i))
    - Data safety and App Privacy for message content and voice audio
    - the content-rating questionnaire (generative AI)
    - a UGC moderation stance
    - the iOS privacy manifest, and CocoaPods for flutter_tts
    - a physical-device check of speech recognition and spoken replies
    - re-check permission_handler 13.1.1
  - From job 008: database backup retention on /account-deletion and in the privacy policy; HTTPS deletion URL in Play Console; Data safety / App Privacy (email, name, messages, images, usage; deletion available); privacy policy matching the deletion page (30-day email path, size-limited logs); VOXA_SUPPORT_EMAIL set in prod.
  - Tag `release-YYYY-MM-DD` on merge.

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
