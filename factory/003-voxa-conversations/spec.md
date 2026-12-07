# Spec: 003-voxa-conversations (Voxa stage 3: Conversations CRUD, Home, and the visual foundation)

## User story
As a signed-in user, I want a Home that shows my conversations in a calm, distinctive interface, where I can create, rename and delete them, so I can organise my chats. As the owner, I want one centralized design system the later screens build on. Chat itself comes in stage 4.

## Scope and non-goals
In: (1) design foundation: `mobile/DESIGN_SYSTEM.md`, centralized tokens and shared components; (2) `conversations` table and 4 owner-scoped endpoints; (3) the Home list with create/rename/delete and incremental pagination; (4) carry-forward items.
Out: messages table/endpoints, AI calls (no `GEMINI_API_KEY` in mobile), opening a conversation, auto-title (stage 4), rate limits, account deletion, redesign of Login/Register/Splash (they only inherit the new tokens, and no layout change), a rewrite of the architecture, any backend scope beyond this spec.
**Temporary behavior (incomplete functionality):** tapping a conversation shows an `AppToast.info` ("Chat arrives soon") until stage 4. It is documented in README "Known limitations" and in build.md, and removed in stage 4.

## Phases (design-direction gate, `visual-review.md` §3B)
- **Phase A: design foundation, then STOP.** Builder writes `mobile/DESIGN_SYSTEM.md`, the tokens, the shared components and a **specimen screen** (type scale, light and dark palette incl. `StatusColors`, spacing, radius, elevation, motion, every component in every state). It captures the specimen in light, dark and text200, writes `design/direction.md` (≤ 40 lines: the direction, which `design/references.md` patterns it uses, open choices such as the typeface and brand), commits, and **stops for owner approval**. Nothing past the specimen is built before approval. The backend does not touch UI, so it may be built in parallel during Phase A; it is merged only through the normal Phase B review.
- **Phase B: Home + backend + carry-forward**, on the approved tokens. Then the visual loop (`visual-review.md` §3A) runs until `VISUAL: PASS` (threshold **90**, design-foundation), then formal review.

## Design foundation (Phase A)
- **Tokens, centralized** through `ThemeData`, `ColorScheme`, `TextTheme` and `ThemeExtension`s in `core/theme/`: typography scale, color roles (light + dark, AA contrast), `StatusColors` (success/warning/info/danger with on-colors), `AppSpacing` (4..48), `AppRadius`, elevation (prefer surface tone over shadow), `AppMotion` (150/250/400 ms plus curves), and component tokens (row height, dialog and toast sizes, max content width). No hard-coded colors, sizes or durations in feature code.
- **Identity:** a distinctive, premium look, not generic Flutter. Typography carries the personality, one accent used with purpose, and no excess of cards, gradients, shadows, borders or decoration (`ui-system.md` §1). It cites `references.md` patterns and never copies any app's look, name, colors or assets.
- **Components (`presentation/widgets/`):** `AppToast` (§6, custom Overlay, no package), skeletons (`skeletonizer`, shaped like the real rows), `AppDialog` (confirm, destructive confirm, input with inline validation), `AppButton` (primary, secondary, tertiary, destructive, icon; spinner inside, width kept), `StateView` / `AsyncStateSwitcher` plus empty and error states, paginated-list footer (loading skeleton rows, load-more error with Retry, end of list).
- **Responsive and accessible:** adapt by width (`LayoutBuilder`; compact < 600, medium 600..840, expanded >= 840) with a centered readable max width (about 640..720dp) on medium and expanded, never edge-to-edge rows. Touch targets >= 48dp, AA contrast in both themes, 200% text without overflow (the timestamp stacks under the title at large text), semantics labels and custom actions, live-region announcements (polite for success, assertive for errors), and **reduced motion** (`MediaQuery.disableAnimations` turns motion off or to a plain fade).
- `DESIGN_SYSTEM.md` records the direction, every token, component looks, the packages and the typeface decision (`ui-system.md` §11). Changing it later needs owner approval.

## Backend (`com.omar.voxa.conversation`, same style as `auth` and `user`)
- **Migration `V3__conversations.sql`** (forward-only, never edit V1/V2): `conversations(id uuid PK, user_id uuid NOT NULL REFERENCES users ON DELETE CASCADE, title varchar(100) NOT NULL, created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now())`. Named constraints (`ck_conversations_title_length` is `char_length(title) BETWEEN 1 AND 100`). Index `ix_conversations_user_updated (user_id, updated_at DESC, id DESC)` serves the list query and the FK.
- **Entity** `Conversation` (Hibernate `GenerationType.UUID`, `Instant` fields, `ddl-auto: validate`), `ConversationRepository` (derived queries always include `userId`), `ConversationService`, `ConversationController`, `dto/`.
- **Endpoints** under `/api/v1/conversations`, all `@SecurityRequirement(bearerAuth)`; the user id comes only from `@AuthenticationPrincipal`:

| Method, path | Request | Success | Errors |
|---|---|---|---|
| `GET ?page=0&size=20` | size 1..50 (default 20), page >= 0 | 200 `{items:[{id,title,createdAt,updatedAt}], page, size, hasNext}`, ordered `updated_at DESC, id DESC`, caller's rows only, Spring `Slice` (no COUNT) | 400 VALIDATION_ERROR on bad paging; 401 |
| `POST` | `{title?}` (blank or missing becomes "New chat") | 201 + `Location`, body = one item | 400 VALIDATION_ERROR |
| `PATCH /{id}` | `{title}` required, trimmed, 1..100 code points (reuse `CodePointLength`), no control characters | 200 item, `updated_at` bumped | 400, 404 |
| `DELETE /{id}` | none | 204 (permanent) | 400 (malformed id), 404 |

- **Owner scoping:** a nonexistent id and another user's id both return the same 404 `CONVERSATION_NOT_FOUND` (new `ErrorCode`, generic message, no id echoed). Lookups use `findByIdAndUserId`; delete is `deleteByIdAndUserId` (0 rows becomes 404). A malformed UUID returns 400 VALIDATION_ERROR via `GlobalExceptionHandler`. `docs/voxa-spec.md` line 64 ("403 otherwise") is amended to 404; `FORBIDDEN` stays unused.
- Titles are user data: never logged, never in exception messages or `ErrorResponse`. Logs carry user id and conversation id only. `docs/openapi.yaml` is regenerated and the README stage 3 row is marked Done. Stage 4 adds `messages ... ON DELETE CASCADE` itself.

## Mobile (layers as today: data / domain / presentation, Riverpod, go_router)
- **data:** `ApiEndpoints.conversations`; `ConversationDto`, `ConversationPageDto`, create and rename request DTOs; `conversation_remote_data_source(_impl)` via `WebServices` with `requiresAuth`; `conversation_mapper` (invalid payload throws `ServerException.invalidResponse()`); `conversation_repo_impl`.
- **domain:** `Conversation`, `ConversationPage`, `ConversationRepo`, use cases `List/Create/Rename/DeleteConversationUseCase`.
- **presentation:** `ConversationsViewModel` (`AsyncNotifier`: items + `hasNext` + load-more state; `AsyncValue.guard`), `HomeScreen` replaces the placeholder (log-out stays reachable, e.g. a profile menu).
- **Home states** (animated switch keyed by state, `ui-system.md` §7): **loading** = skeleton rows with the final row anatomy (after about 200 ms, never a page spinner); **empty** = brand-fit icon or illustration, "Your conversations will appear here", one "New chat" next step, no exclamation marks; **error** (list empty) = "Unable to load conversations" with Retry, no raw exception text; **populated** = typography-led rows (one-line title, muted relative date, no per-row icon, spacing or tone instead of borders; quiet recency headers in sentence case), pull-to-refresh that keeps rows visible, extended FAB "New chat" that shrinks on scroll. A failed refresh with rows shown keeps them and uses `AppToast.error` with Retry.
- **Pagination (`ui-system.md` §4A):** prefetch with about one screen of rows left; the footer shows 1..2 skeleton rows while loading; a failed page keeps the rows and shows an inline message with Retry (no toast; auto-loading pauses until Retry); the end shows nothing or a quiet marker; no second request while one is in flight; rows de-duplicated by id; scroll position is preserved.
- **Create:** FAB calls POST (disabled while in flight), the row appears at the top, `AppToast.success`.
- **Rename (inline validation, §4B):** long-press or row menu opens `AppDialog` input, prefilled and selected, "Rename" / "Cancel". Validation mirrors the server (trim, 1..100 code points), shows the error as `errorText` in specific words ("Title can't be empty", "Up to 100 characters"), never on an untouched field, announces to screen readers, and keeps focus. A server rejection maps back to the field and the dialog stays open. Optimistic update with rollback.
- **Delete (permanent, explicit confirmation):** swipe (`Dismissible`) **opens** the confirm dialog "Delete conversation?" / "This permanently deletes the conversation and its messages." / "Cancel" (safe default) and "Delete" (destructive role); Cancel returns the row. Also reachable through a visible row menu and semantics custom actions (no swipe needed). On confirm the row is removed with `AppToast.success` (no Undo); on failure it is restored with `AppToast.error`. A 404 on rename or delete means "already gone" (row removed, info toast).
- **Navigation:** `/home` plus a debug-only or test-only route for the specimen screen (never reachable in release). No route strings outside `AppRoutes`.

## Dependencies (each passes `ui-system.md` §10: compatibility/maintenance, size and performance, compile-and-test probe on the pinned Flutter, why native is not enough; recorded in `DESIGN_SYSTEM.md`)
| Package | Why / note |
|---|---|
| `skeletonizer` ^3.0.0 | Skeletons shaped like real rows (approved list). |
| `animations` ^3.0.0 | Shared-axis/fade-through for the state switcher; add only if used. |
| `flutter_animate` ^4.5.2 | Add only if a motion cannot be done with implicit animations; otherwise not installed. |
| Bundled typeface asset (+ `google_fonts` with `allowRuntimeFetching = false`, or plain pubspec fonts) | The typeface and brand choice is **decided in Phase A and approved by the owner**; check the license (OFL), bundle the files, no runtime fetch. |
No toast package; no other package without the four checks.

## Carry-forward mapping (each item ticked in build.md)
| Item | Decision |
|---|---|
| 002 #16 in-memory token cache | DO. `TokenStorage` decorator caches tokens in memory, written through on save and clear, reads secure storage only on a cold cache. Test: a second read does not hit the storage fake. |
| 002 stale `TOKEN_INVALID` ending a new session | DO. `AuthInterceptor` ends the session on TOKEN_INVALID only if the failed token is still the stored access token. Test: a late 401 for an old token after refresh or re-login leaves the new session intact. |
| 002 #10 and log follow-up 4 (`log_error_verbosity=terse`) | DO. Compose `postgres` gets `command: ["postgres","-c","log_error_verbosity=terse"]`. `DuplicateEmailIntegrationTest` also asserts the Postgres container log has no `Key (lower(email))=` (negative control: default verbosity shows it). README note for managed Postgres. |
| Log follow-up 1 | DO. Rewrite `dio_logging_test` to capture via `debugPrint` on the production logger branch (no injected `logPrint`), with a request carrying a token and password in the body. |
| Log follow-up 2 (`ServerException(... INVALID_CREDENTIALS ...)` device line) | DO. Find the sink, document it in build.md, cover it with capture, and fix it if it prints more than code and status. |
| Log follow-up 3 | DO. Home and login error paths run under capture; assert no tokens, passwords, emails or titles; record a negative control in build.md. |
| Log follow-up 5 | DO. Test helper `captureErrors()` wraps `FlutterError.onError`, `PlatformDispatcher.instance.onError` and `debugPrint`; production handlers in `main.dart` log type and code only. |
| 002 #1-9 release blockers (account deletion, privacy, demo account, signing, HTTPS, iOS target, privacy manifest, backup rules, manifest check) | DEFER to stage 8 and release prep. README "Pending before release" unchanged. |
| 002 #11-15 (purge job, revoke race, register transactions, DB pin and backup, BCrypt re-measure) | DEFER to stage 8 hardening; unrelated to conversations. |
| 002 #17 APK size baseline, #18 auth-screen UX, #19 Swagger click, #20 rate limits, #21 store KB | DEFER: #17 and #18 to the polish pass, #19 is a human check, #20 is stage 8, #21 is `/improve`. |

## Acceptance criteria
1. **Gate:** Phase A ends with committed `DESIGN_SYSTEM.md`, tokens, components, a specimen screen, specimen screenshots in light, dark and text200, and `design/direction.md`. No Home work starts before the owner approves.
2. Given a user with no conversations, Home shows the empty state with "New chat"; tapping creates one and shows it at the top.
3. GET returns only the caller's conversations, newest first, in pages; `hasNext` is correct on the last page; `size=51`, `size=0`, `page=-1` return 400.
4. POST with no or blank title yields "New chat"; 100 code points (with emoji) is accepted; 101 or a control character returns 400. PATCH renames and bumps `updated_at`; blank returns 400.
5. As user B, GET/PATCH/DELETE on user A's id returns 404 `CONVERSATION_NOT_FOUND` identical to a random id, and A's row is unchanged. A malformed id returns 400. No token returns 401.
6. Delete is permanent and always confirmed: swipe opens the dialog, Cancel returns the row, Confirm removes it; it is also reachable without swiping (menu and semantics actions). A second DELETE returns 404.
7. Home has polished loading (skeleton), empty, error + Retry and populated states. Pagination meets §4A: footer skeleton, inline load-more error with Retry, end of list, no duplicate requests. Rename validation is inline and accessible (§4B).
8. All feedback uses `AppToast` (no `showSnackBar` in feature code); all colors, sizes, durations come from tokens.
9. Layout adapts at compact, medium and expanded widths with a readable max width; 48dp targets, AA contrast, 200% text without overflow; reduced motion honored; semantics and announcements present.
10. Tapping a conversation shows the info toast and is listed in README "Known limitations" and in build.md.
11. **The UI cannot be approved from Dart source alone.** Every screen needs real screenshots (light, dark, text200, plus compact and expanded for Home, and every state) opened by an independent reviewer; the visual loop must end at `VISUAL: PASS` (>= 90, no blocking finding) before formal review, and a missing or stale image is a fail.
12. All carry-forward DO rows are done and ticked; DEFER rows state their reason in build.md.
13. `./mvnw test`, `flutter analyze` and `flutter test` pass locally and in CI. End-to-end evidence on `docker compose up -d --build`: curl transcript with DB rows plus emulator screenshots.

## Test plan
| Level | Tests |
|---|---|
| Backend unit | `ConversationServiceTest` (owner scoping, default title, trim, 404 on foreign id, `updated_at` bump with fixed `Clock`) |
| `@WebMvcTest` | `ConversationControllerTest`: every endpoint, 401, 400 cases (paging, title length, control chars, malformed UUID), 404 body equality (foreign vs random), no title in error bodies |
| Integration (Testcontainers `postgres:16-alpine`) | `ConversationFlowIntegrationTest`: two users, CRUD, 3 pages with `updated_at` ties, cross-user 404 for all verbs, cascade on user delete; `SchemaMigrationIntegrationTest` extended for V3 (title CHECK rejects 0 and 101, index exists) |
| Log capture, backend | Capture logback output over the integration flow: no JWT, password, `Bearer` or sentinel title (`SENTINEL-TITLE-9f3`). Negative control: a test logger that logs the sentinel makes the same assertion fail. Postgres container log check as above. |
| Mobile unit | repo and data source (mapping, invalid payload, error mapping), view model (load, append without duplicates, no second request in flight, load-more failure keeps rows, create, rename rollback, delete restore, 404 as gone), token cache, `auth_interceptor_test` stale-token case |
| Widget | `home_screen_test` (skeleton, empty, error + Retry, populated, footer states, create, rename validation, delete confirm and cancel, swipe-cancel, non-swipe delete, toast shown); specimen and component tests (`AppDialog`, `AppButton`, `AppToast`, `StateView`) |
| **Overflow tests** | Home, dialogs, toast, footer and specimen: 100-char title and an unbroken long word, at 2.0x text scale, 320dp and expanded width, light and dark, `tester.takeException()` null; reduced-motion test |
| Mobile log capture | Follow-ups 1, 3 and 5 above, each with a recorded negative control |
| Visual | Screenshot set per `visual-review.md` §1 (Phase A specimen; Phase B Home states and variants), `evidence/README.md` with the 6 questions, visual loop iterations in `visual/iter-<k>.md` |

## Files expected to change
- Backend new: `conversation/*`, `V3__conversations.sql`, the tests above. Modified: `ErrorCode`, `GlobalExceptionHandler` (if needed), `docs/openapi.yaml`, `docs/voxa-spec.md` (403 to 404), `README.md` (stage row, Known limitations), `docker-compose.yml`, `DuplicateEmailIntegrationTest`, `SchemaMigrationIntegrationTest`.
- Mobile new: `DESIGN_SYSTEM.md`, theme tokens and extensions in `core/theme/` (incl. `app_motion.dart`, `status_colors.dart`), shared widgets in `presentation/widgets/`, specimen screen, font assets, the data/domain/presentation files above, cached token storage, `captureErrors` helper. Modified: `app_theme.dart`, `home_screen.dart`, `api_endpoints.dart`, `providers.dart`, `app_router.dart`/`app_routes.dart`, `auth_interceptor.dart`, `main.dart`, `pubspec.yaml`, `dio_logging_test.dart`, `home_screen_test.dart`, `app_harness.dart`, `fakes.dart`.
- Job artifacts: `design/direction.md`, `evidence/`, `visual/iter-*.md`, `build.md`.
