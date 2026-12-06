# Security Best Practices

**Scope**: [all] [security]

---

## Authentication

- **Use prepared statements or parameterized queries for all database operations**: Never interpolate user input into SQL strings.
  - **Why**: Prevents SQL injection attacks.
  - **Source(s)**: OWASP SQL Injection (https://owasp.org/www-community/attacks/SQL_Injection), verified 2026-12-05
  - **Scope**: [all] [security] [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Store passwords using strong hashing**: bcrypt, Argon2, or scrypt. Never use MD5, SHA1, or plain text.
  - **Why**: If database is breached, attackers still can't derive passwords.
  - **Source(s)**: OWASP Password Storage (https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Never send passwords over unencrypted connections**: Always use HTTPS (TLS 1.2+).
  - **Why**: Prevents man-in-the-middle attacks capturing credentials.
  - **Source(s)**: OWASP Transport Layer (https://owasp.org/), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Implement account lockout after failed login attempts**: Lock account for 15-30 minutes after 5 failed attempts.
  - **Why**: Prevents brute-force password guessing.
  - **Source(s)**: OWASP Authentication Cheat Sheet (https://cheatsheetseries.owasp.org/cheatsheets/Authentication_Cheat_Sheet.html), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Authorization

- **Implement principle of least privilege**: Users get only the permissions they need.
  - **Why**: Limits damage if an account is compromised.
  - **Source(s)**: OWASP Authorization (https://owasp.org/www-community/attacks/Broken_Access_Control), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Check authorization on every request**: Don't rely on frontend checks alone. Backend must verify user has permission for the action.
  - **Why**: Frontend can be bypassed; backend is the enforcer.
  - **Source(s)**: OWASP Broken Access Control (https://owasp.org/), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Secrets & Credentials

- **Never commit secrets to version control**: Not even in comments or `.env` files. Use environment variables or secrets management.
  - **Why**: Secrets in git are permanent; can be recovered even if deleted.
  - **Source(s)**: OWASP Secrets Management (https://owasp.org/), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Never log passwords, tokens, session IDs, API keys, connection strings or PII, including logs produced by libraries**: Not even in debug logs. Library logs count too: DB driver error detail, ORM exception logging, HTTP client loggers, catch-all exception handlers and the DB server log. Verify with the log-capture test rule below.
  - **Why**: Logs may be collected/exposed; credentials in logs enable account takeover.
  - **Source(s)**: OWASP Logging Cheat Sheet, "should usually not be recorded directly in the logs": session identification values, access tokens, PII, authentication passwords, database connection strings, encryption keys (https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html), verified 2026-12-06
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-06

- **Verify every "never in logs" requirement with an automated log-capture test on the real code path**: Run the real framework, DB driver/ORM and production logger configuration (a real DB via Testcontainers, not a mock or an in-memory DB). Capture all log output. Drive every error path the spec names (constraint violations, 401/403, failed token refresh, validation errors), not only the happy path. Assert that the event *was* logged, so the absence checks are not vacuous. Then assert that the planted sensitive values are absent. Record a negative control: the test fails with the protection removed. Greps of happy-path runs and tests with mocked exceptions do not count.
  - **How (backend, Spring Boot)**: `@ExtendWith(OutputCaptureExtension.class)` plus an injected `CapturedOutput`. It captures only `System.out`/`System.err`, so keep a console appender active in tests. Log4j2 needs `follow="true"` on the console appender. JUL needs `LogManager.getLogManager().readConfiguration()` in `@AfterEach`. **Flutter**: see flutter-conventions.md, "Logging & Log-Safety Tests".
  - **Why**: Leaks come from library layers that run only on real error paths: driver error detail, ORM exception logging, HTTP client loggers and catch-all handlers. A mock cannot show what a library logs.
  - **Source(s)**: OWASP Logging Cheat Sheet, Verification: "Ensure the logging is working correctly and as specified"; "verify that test values placed in sensitive URL components and form fields are absent" (https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html), verified 2026-12-06. Spring Boot OutputCaptureExtension (https://docs.spring.io/spring-boot/reference/testing/test-utilities.html, https://docs.spring.io/spring-boot/api/java/org/springframework/boot/test/system/OutputCaptureExtension.html), verified 2026-12-06. Testcontainers (https://java.testcontainers.org/modules/databases/), verified 2026-12-06
  - **Scope**: [all] [security] [testing]
  - **Added**: 2026-12-06
  - **Last verified**: 2026-12-06

- **Rotate secrets regularly**: Change API keys, database passwords, tokens every 90 days.
  - **Why**: Limits window of exposure if a secret is compromised.
  - **Source(s)**: Secret Rotation Best Practices, verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Input Validation

- **Validate and sanitize all user input**: Check type, length, format, and allowed values on the backend.
  - **Why**: Prevents injection attacks, buffer overflows, and invalid state.
  - **Source(s)**: OWASP Input Validation (https://owasp.org/www-community/attacks/xss/), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Reject before accepting**: Default to rejecting input unless you can prove it's safe.
  - **Why**: Whitelist approach catches edge cases better than blacklist.
  - **Source(s)**: OWASP Input Validation, verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Cross-Site Request Forgery (CSRF)

- **Use CSRF tokens for state-changing operations**: Generate a unique token per session; require it in POST/PUT/DELETE requests.
  - **Why**: Prevents attackers from tricking users into performing unwanted actions.
  - **Source(s)**: OWASP CSRF (https://owasp.org/www-community/attacks/csrf), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Cross-Site Scripting (XSS)

- **Escape HTML output in templates**: Don't output user input directly in HTML.
  - **Why**: Prevents injected JavaScript from running in other users' browsers.
  - **Source(s)**: OWASP XSS (https://owasp.org/www-community/attacks/xss/), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use Content Security Policy (CSP) headers**: Restrict where JavaScript can be loaded from.
  - **Why**: Mitigates XSS attacks even if escaping is missed.
  - **Source(s)**: CSP (https://developer.mozilla.org/en-US/docs/Web/HTTP/CSP), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## HTTPS & Transport

- **Use HTTPS for all endpoints**: Redirect HTTP to HTTPS. Use HSTS headers.
  - **Why**: Encrypts data in transit; prevents man-in-the-middle attacks.
  - **Source(s)**: OWASP Transport Layer (https://owasp.org/), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use TLS 1.2 or higher**: Don't allow TLS 1.0 or 1.1.
  - **Why**: Older TLS versions have known vulnerabilities.
  - **Source(s)**: TLS Versions (https://www.ssl.com/article/tls-1-2-vs-tls-1-3/), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Data Privacy

- **Never store PII longer than necessary**: Delete old user data after retention period expires.
  - **Why**: Reduces risk if database is breached; complies with GDPR/CCPA.
  - **Source(s)**: GDPR Data Minimization (https://gdpr-info.eu/), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Encrypt sensitive data at rest**: Use database encryption or application-level encryption for PII.
  - **Why**: Protects data if storage is stolen.
  - **Source(s)**: OWASP Encryption (https://owasp.org/), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Dependency Management

- **Keep dependencies up to date**: Regularly patch frameworks, libraries, databases.
  - **Why**: Security vulnerabilities are fixed in updates.
  - **Source(s)**: Dependency Management Best Practices, verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Scan for known vulnerabilities**: Use tools like Snyk, OWASP Dependency-Check, or native scanning.
  - **Why**: Identifies vulnerable dependencies before they're exploited.
  - **Source(s)**: Dependency Scanning (https://snyk.io/), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05
