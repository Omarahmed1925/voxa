# Knowledge Base Changelog

**Seed: 2026-12-05 — Initial knowledge base from improvement cycle research**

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
