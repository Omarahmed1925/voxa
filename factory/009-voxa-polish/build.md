## Implementation Summary (job 009, round 1)

Spec audit, test-gap audit and carry-forward file:line list: [audit.md](audit.md). Screens: [evidence/README.md](evidence/README.md).

### Files Changed (71 files outside factory/; branch commits 8778c83..HEAD)
- Backend: `auth/LoginThrottle.java`, `LoginFailureStore.java`, `AuthRateLimitProperties.java`, `IpRateLimiter.java`, `AuthService/AuthController/MeController/AccountDeletionService` (client IP passed in); `db/migration/V9__login_failures_per_source.sql`; `message/ChatStreamWorkers.java`, `ChatStreamService.java`; `usage/UsageService.java`, `UsageCounterRepository.java`, `UsageLimitsProperties.java`; `config/OpenApiConfig.java`; `application.yml`, `docker-compose.yml`.
- Mobile: `login_screen.dart`, `register_screen.dart` (AppButton, centred link), `widgets/app_button.dart`, `attempt_wait.dart`, `assistant_screen.dart`, `home_screen.dart`, `profile_screen.dart` + `profile/profile_usage_section.dart`, `profile/delete_account_dialog.dart`, `core/util/breakable_email.dart`, `image_viewer.dart`, `gallery_screen.dart`; `submit_button.dart` deleted.
- Release-prep: `AndroidManifest.xml`, `res/xml/backup_rules.xml`, `res/xml/data_extraction_rules.xml`, `ios/Podfile`, `ios/Runner/PrivacyInfo.xcprivacy`, `project.pbxproj`.
- CI/docs: `.github/workflows/ci.yml`, `.github/scripts/check-mobile-secrets.sh`, `check-readme-images.sh`, `README.md`, `.env.example`, `docs/openapi.yaml`, `docs/screenshots/gallery-dark.jpg`, `profile-large-text.jpg`.

### Tests Added
- Backend: `OpenApiSyncTest` (+negative control), `ChatStreamWorkersTest`, `UsageRetentionIntegrationTest`, `ConnectionHygieneIntegrationTest`, `AuthThrottleIntegrationTest` (per-source lock, network limit, ceiling, total cap over 20 /64s in 3 /48s, known-good sources capped/expire/deleted), V9 schema test.
- Mobile: `chat_repo_impl_test`, `conversation_repo_impl_test`, `auth_state_notifier_test`, `release/release_config_test`, login/register overflow 320dp/tablet ×1/×2, throttle-without-wait banner, countdown + destructive contrast.

### Acceptance Criteria Status
- ✓ A 1-5 audit table, compose from a clean clone, fake-AI end to end, key/history grep, routes (audit.md)
- ✓ B 6-8 OpenApiSyncTest, regenerated yaml (18 paths, 3 new error codes), README command
- ✓ C 9-11 README sections, stage 9 "Done when job 009 merges", at most 6 JPEGs, each under 250 KB (the `check-readme-images.sh` limit; actual 35-98 KB), CI check
- ✓ D 12, 14 grep gate (planted key fails, not committed), `--fatal-infos`, README image check. 13: no new job, two grep steps (~1 s) before Flutter setup; baseline CI run 48414245856: backend 3m38s, mobile 1m58s; after-durations need the pushed head (orchestrator)
- ✓ E 15-17 all items (audit.md, file:line); ✓ F 19 backup off + exclusions (merged debug manifest shows `allowBackup="false"`, both rule files), iOS 15.0 ×3 + Podfile, privacy manifest skeleton (plistlib parse + test)
- ✓ G 21-22 gap audit, new repo/provider tests; ✓ H 23 below; 24: see Deviations

### Test results (baseline 008: backend 406, mobile 682)
- Backend `./mvnw -B verify` (JDK 21 image, repo root mounted): **426 tests, 0 failures, 0 skipped** (+20; OpenApiSyncTest ran: 3), BUILD SUCCESS, 05:07 min.
- Mobile `dart format --set-exit-if-changed` + `flutter analyze --fatal-infos` (No issues found) + `flutter test`: **708 passed** (+26).
```
[INFO] Tests run: 1, Failures: 0, Errors: 0, Skipped: 0, Time elapsed: 4.858 s -- in com.omar.voxa.user.ActiveUserCacheRaceIntegrationTest
[INFO] Tests run: 9, Failures: 0, Errors: 0, Skipped: 0, Time elapsed: 1.905 s -- in com.omar.voxa.user.MeControllerTest
[INFO] Results:
[INFO] Tests run: 426, Failures: 0, Errors: 0, Skipped: 0
[INFO] BUILD SUCCESS
[INFO] Total time:  05:07 min
No issues found! (ran in 6.1s)
00:31 +707: .../voice_controls_test.dart: fits: listening, speaking, keyboard at Size(1280.0, 800.0), text x2.0, dark
00:31 +708: All tests passed!
```

### Review shots (evidence/, JPEG)
1. `v2-login-dark-text200.jpg` — AppButton, centred link after the self-check fix
2. `v1-assistant-busy-light.jpg` — muted countdown ink
3. `v1-profile-light-text200.jpg` — email breaks after `@`, near-limit bar
4. `v1-delete-dialog-dark.jpg` — dark destructive fill
5. `v1-viewer-dark.jpg` — hairline Close disc, caption clear of the home bar
6. `v1-gallery-dark.jpg` — tiles in dark

### Deviations
- V9 migration added although the request said no schema changes: the coordinator's throttle instructions (security MEDIUM). Throttle design frozen after the third message.
- OpenApiSyncTest is skipped (with a reason) when only `backend/` is mounted; it never skips when `CI` is set.
- Capture used a clean-clone stack `voxa009` (own volumes, `.env` from `.env.example`, `POSTGRES_HOST_PORT=5541`), not `-p voxa`; removed afterwards (`down -v`), `docker compose -p voxa stop` run too. Not the owner's `.env`.
- AC24: flutter output 0 hits (`eyJ`, `Bearer `, `AIza`, sentinels). Maven output: 0 `AIza`; 2 `Bearer eyJ…` lines, both the deliberate negative controls (`ImageLoggingIntegrationTest:270`, `ChatStreamLoggingIntegrationTest`) that log a throwaway Testcontainers user's token to prove the capture catches it. The capture container's log was not grepped before its removal.

### Deferred to release job (reasons)
- Report reply/image and Gemini consent screen: need backend endpoints, a table and policy decisions. Privacy policy, Data safety / App Privacy / rating forms, demo account, upload-key signing, HTTPS + explicit `prod`, release manifest + target API check, Mac build/CocoaPods/privacy report, `permission_handler` re-check: release job (README "Pending before release").
- Keyset paging for conversations (API change); refresh-token purge and per-user revoke race (database design); idempotency beyond `clientMessageId` (failed turn kept only while the screen is open); store knowledge-file updates and OFL rule (improve queue); Gboard-banner recaptures (emulator keyboard).

### Proposed DESIGN_SYSTEM.md additions (owner approval)
- `imageCanvas` token (light paper behind transparent generated art in both themes).
- Dark destructive verb = `errorContainer` / `onErrorContainer` fill (light keeps `error` / `onError`).
- `streamCaretWidth` token and a `destructiveOutlined` button variant (from earlier jobs).
- Muted-countdown rule: a waiting action shows `onSurfaceVariant`, never the 38% disabled ink.
