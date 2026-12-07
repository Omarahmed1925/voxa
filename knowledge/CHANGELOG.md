# Knowledge Base Changelog

**Seed: 2026-12-05 — Initial knowledge base from improvement cycle research**

---

## 2026-12-07 — Evidence stays local; squash merges (owner's factory-rule change)

**Changes**:
- **Screenshots:**
  - Evidence screenshots are never committed: `factory/*/evidence/` is git-ignored and reviews cite them by filename.
  - The format is JPEG, at most 720 px wide, quality about 80 (`factory/tools/evidence_jpeg.py`).
  - The only committed images are 4–6 README shots in `docs/screenshots/`.
- **Review set:** build.md lists 6 or fewer review shots. Each reviewer opens at most 6 images per round or visual iteration.
- **Length caps:** `evidence/README.md` ≤ 30 lines; `research/*.md` and `design/references.md` ≤ 60 lines.
- **New agent:** `design-researcher` (sonnet, medium) replaces the opus researcher for design references.
- **Merging:** jobs are squash-merged into main (one commit per job) after the full local test suites pass. Only main is pushed; job branches never are.
- **Existing evidence:** for jobs 001–005 it was converted to JPEG and untracked; the files stay on disk. Git history was not rewritten.

**Files**: visual-review.md §1–3B and §5, builder, reviewer-ui, reviewer-ux, researcher, design-researcher (new), factory and flutter-factory skills, docs/factory-speed-rules.md §10–11, .gitignore

**Source**: the owner. Job 003's evidence was 19 MB and slowed pushes.

---

## 2026-12-06 — Toast limit and shared-widget location (owner's decision)

**Changes**:
- `AppToast` shows one toast at a time, and a new one replaces it (it was at most 2). The toast's height is the same with or without an action. The surface style is recorded per app in DESIGN_SYSTEM.md.
- Shared widgets live in one app-wide folder (e.g. `lib/widgets/`), not `presentation/widgets/`.

**Files**: ui-system.md §4 and §6, SKILL.md §14A, knowledge/flutter-conventions.md

**Source**: owner's decision while approving job 003's design direction.

---

## 2026-12-06 — Visual loop and design-direction gate (human-directed factory-rule change)

**Improvements**: `.claude/skills/flutter/visual-review.md` §3, §3A, §3B; `ui-system.md` §3, §4, §4A, §4B, §10; SKILL.md §14A; builder; reviewer-ui; flutter-factory skill; CLAUDE.md

**Changes**:
- Every UI job runs a visual loop: run the app, capture screenshots, a fresh reviewer-ui in visual mode inspects the images (`visual/iter-<k>.md`), the builder fixes, and this repeats until `VISUAL: PASS`; after 4 iterations, needs-human.
  - It replaces the builder's "one pass, not a loop".
  - No UI approval comes from source code alone.
  - The loop runs before round 1, isn't a review round, and leaves WAIT FOR ALL and the 2-round limit unchanged.
- Design-foundation jobs (they create or change DESIGN_SYSTEM.md):
  - reference research by a researcher;
  - a specimen screen and `design/direction.md`;
  - the owner approves before feature screens are built;
  - reviewer-ui and reviewer-ux run on opus, with UI ≥ 90.
- Components: `AppButton` variants and `AppDialog` (confirm, destructive, input).
- Rules: a paginated-list footer (§4A), inline-validation rules (§4B), a readable max width on medium and expanded widths, and bundled fonts with no runtime fetching.

**Sources**: owner's request (2026-12-06), plus the existing sources in ui-system.md (Material 3, HIG, WCAG 2.2).

---

## 2026-12-06 — Improve cycle: agent output contract + real-stack log-capture tests

**Improvements**: security.md, database.md, flutter-conventions.md, swe-conventions.md; factory, flutter-factory and improve skills

**Changes**:
- security.md:
  - new rule: "never in logs" is verified by a log-capture test on the real code path. The test asserts the event was logged, the values are absent and error paths are covered, with a recorded negative control.
  - the never-log rule now covers library and driver logs.
- database.md: pgjdbc `logServerErrorDetail=false` in every environment; Postgres `log_error_verbosity = terse`; the PII rule now covers driver/ORM messages and the server log.
- flutter-conventions.md: new section "Logging & Log-Safety Tests" (capture via `debugPrint` and a print zone, built as in production; dio LogInterceptor headers default to on).
- swe-conventions.md: an exception to "mock external dependencies" for log-safety and driver behavior, which use real-stack integration tests.
- Skills:
  - Preconditions at job/cycle start.
  - An output contract: each agent writes its exact `output_file`; the orchestrator checks the file exists after every stage; the fallback keeps the agent's first line and ends in needs-human.

**Sources**:
- OWASP Logging Cheat Sheet
- Spring Boot OutputCaptureExtension docs
- Testcontainers
- pgjdbc README
- PostgreSQL docs, runtime-config-logging ("TERSE excludes the logging of DETAIL, HINT, QUERY, and CONTEXT")
- Flutter debugPrint/DebugPrintCallback, Dart ZoneSpecification, dio LogInterceptor
- All verified 2026-12-06, plus the retros of jobs 001 and 002.

**Rationale**: Both lessons recurred in 2 jobs. The eval was skipped because there are no eval tasks yet; this was decided on the evidence-first basis (factory/improvements/2026-12-06-output-files-log-capture/).

---

## 2026-12-06 — UI/UX system reconciled with the owner's document

**Improvements**: `.claude/skills/flutter/ui-system.md`, SKILL.md §14A, reviewer-ux

**Changes**:
- The 6 screen questions, the anti-generic rules ("strictly avoid" / "prioritize") and the rubric (10 areas × 10) now come from `docs/ui-ux-system.md` and replace the assistant's drafts.
- The M3/HIG specifics are kept as project additions: 48dp targets, AA contrast, 200% text, reduced motion, M3 surface roles, and no unthemed defaults.
- The component list and DESIGN_SYSTEM.md contents were extended from the owner's document. A design-direction sequence was added for the design-system job. Package candidates were added but not yet verified: google_fonts, flutter_svg, cached_network_image, lucide_icons_flutter, shadcn_ui.
- Unchanged:
  - the factory thresholds (≥ 85 development, ≥ 90 release);
  - the blocking findings that force CHANGES;
  - the one-pass builder self-check;
  - the AppToast rules, which remain the owner's deliberate choices.
- The "pending human review" marks were removed.

**Sources**: `docs/ui-ux-system.md` (owner), plus the sources in the entry below.

---

## 2026-12-06 — Flutter UI/UX system (human-directed factory-rule change)

**Improvements**: flutter-conventions, .claude/skills/flutter (ui-system.md, visual-review.md, §14A), reviewer-ui/ux/code/performance, builder, approver, flutter-factory routing

**Changes**:
- Added 4 rules to `flutter-conventions.md` (UI & Widgets): skeleton loading, top `AppToast` instead of default SnackBars (dialog for critical decisions), motion tokens + reduced motion (`disableAnimations` OR `reduceMotion`), touch targets ≥ 48dp.
- Added the `-bin` Gradle distribution rule (Toolchain Baseline). Its source is not yet fetched; marked for `/improve`.
- Updated the BlocListener rule: snackbars → `AppToast`.

**Sources**:
- Apple HIG: Loading, Motion, Accessibility.
- M3: Snackbar guidelines, Accessibility designing.
- Flutter API: Durations, MediaQueryData.disableAnimations.
- pub.dev: skeletonizer, toastification, animations, flutter_animate.
- A compile and widget-test probe on Flutter 3.50.2 + material_ui 1.12.0.
- All read or run 2026-12-06.

**Rationale**: Directed by the project owner as a factory-rule change, so no eval cycle was run (no eval tasks exist yet). The 6 screen questions, the anti-generic rules and the UI rubric in `ui-system.md` were drafted by the assistant from these sources, because the intended source document was not available. They were reconciled with the owner's document on 2026-12-06 (see the entry above).

---

## 2026-12-05 — Initial Knowledge Base

**Improvements**: swe-conventions, backend-performance, database, security, flutter-conventions, store-google-play, store-app-store

**Changes**:
- Added 8 rules to `swe-conventions.md` (architecture, naming, testing, git, API design, documentation, error handling, code review)
- Added 11 rules to `backend-performance.md` (HTTP caching, pagination, N+1 prevention, caching strategy, async, connections, monitoring)
- Added 15 rules to `database.md` (schema design, indexing, migrations, transactions, queries, backups, privacy)
- Added 20 rules to `security.md` (authentication, authorization, secrets, input validation, CSRF, XSS, HTTPS, data privacy, dependencies)
- Added 8 rules to `flutter-conventions.md` (architecture, state management, UI, performance, naming)
- Added 20 rules to `store-google-play.md` (SDK levels, permissions, data, billing, content, sign-in, prohibited behavior, metadata)
- Added 20 rules to `store-app-store.md` (functionality, privacy, permissions, billing, sign-in, content, metadata, prohibited content)

**Sources**:
- swe-conventions: Clean Architecture (Martin), SOLID Principles, Dependency Injection, Clean Code, Testing Best Practices, Git Best Practices, RESTful API Design, Good README, Error Handling, Code Review Best Practices
- backend-performance: HTTP Caching (RFC 7234), HTTP Conditional Requests (RFC 7232), HTTP Compression, REST API Pagination, Query Optimization, Caching Strategies (Redis), Task Queues (Celery), Connection Pooling, Load Testing, APM Best Practices
- database: Database Normalization, PostgreSQL Data Types, Database Constraints, Query Optimization, Composite Indexes, Database Migrations, ACID Transactions, Backup Best Practices
- security: OWASP SQL Injection, OWASP Password Storage, OWASP Transport Layer, OWASP Authentication, OWASP Authorization, OWASP Secrets Management, OWASP Input Validation, OWASP CSRF, OWASP XSS, CSP (MDN), TLS Versions, GDPR Data Minimization, Dependency Scanning (Snyk)
- flutter-conventions: Flutter Skill, Flutter Performance Docs, Flutter ListView Performance, Flutter State Management Best Practices
- store-google-play: Google Play Policy (official), Google Play Target API Level Requirements, Google Play Billing, Google Play Content Rating, Google Play Malware Policy, Google Play Graphic Assets
- store-app-store: App Store Review Guidelines (official), App Store App Privacy, App Privacy Details, Privacy Manifest (Apple Developer), App Store In-App Purchase, App Store Sign in with Apple, App Store App Preview & Screenshots

**Rationale**: Initial seed from primary official sources and verified best practices. Establishes baseline for all future improvements.

---

**Note**: Each rule includes verification date. Rules older than 90 days should be re-verified, especially store policies which change frequently.
