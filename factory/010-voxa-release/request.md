# Request: Voxa release job — store readiness and full-codebase review

Factory: flutter-factory. Release: yes. UI job: yes (any UI the release items add).
Source: factory/backlog.md "Release job" item (release blockers, items from jobs 004–008); docs/voxa-spec.md; knowledge/store-google-play.md, knowledge/store-app-store.md; the 009 build notes (factory/009-voxa-polish/build.md and its "Deferred to release job" list, on main after 009 merges — job 009 may already have done part of the release-prep).
Builds on stage 9; the builder starts only after job 009 is merged into main. Until then the 009 spec and build notes are on branch factory/009-voxa-polish (worktree F:/p/voxa/.wt/009).

Scope (code and config the repo can hold):
- In-app "Report" action for AI replies and generated images (Play AI-generated content policy), reaching the backend and stored for moderation; no message content in logs.
- First-use consent screen naming Google Gemini as the AI provider and what is sent (Apple 5.1.2(i)), stored per user, required before the first chat/voice/image request.
- iOS: PrivacyInfo.xcprivacy complete (required-reason APIs of the app and its plugins incl. cached_network_image / flutter_cache_manager / flutter_secure_storage / shared_preferences if used), deployment target 15.0, usage strings for microphone and speech recognition, CocoaPods readiness for flutter_tts.
- Android: auto-backup exclusion for secure storage, release build config ready for an upload key from key.properties (never committed; documented), current target SDK per the official Play requirement, permission_handler version re-check.
- A release-manifest check (merged manifest / Info.plist permissions are exactly the ones used).
- Privacy policy and account-deletion page text in the repo (docs/privacy-policy.md and the /account-deletion page) consistent with each other and with the code: data collected (email, name, messages, images, voice handled on device, usage counts), Gemini as processor, retention (30-day deletion path, size-limited logs, database backup retention), contact VOXA_SUPPORT_EMAIL.
- docs/store-listing.md: Data safety (Play) and App Privacy (Apple) answers derived from the code, content-rating answers (generative AI), UGC/moderation stance, App Review notes with a demo-account procedure (no real credentials in git).
- Close remaining code-level items deferred by 009.

Owner-only items (list them in build.md as a checklist; do not attempt): signing keys, Play Console / App Store Connect forms, hosting and HTTPS deletion URL, production VOXA_SUPPORT_EMAIL, physical-device check of speech recognition and spoken replies, DESIGN_SYSTEM.md approvals.

Review: all reviewers on opus over the full diff since the root commit (no release-* tag yet); reviewer-ui threshold ≥ 90. On merge, tag release-YYYY-MM-DD.

Constraints: same as earlier jobs (backend-only key, no content in logs, factory rules, squash merge, no DESIGN_SYSTEM.md edits without the owner — collect proposals in build notes).
