# Research: Primary sources for "never-log" requirements verified by real-path log-capture tests

All sources fetched with WebFetch on 2026-12-06. Quotes are verbatim from the fetched page. If a page did not render, that is noted.

## 1. OWASP Logging Cheat Sheet (what must not be logged; verification)
URL: https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html (verified 2026-12-06)
- These items "should usually not be recorded directly in the logs, but instead should be removed, masked, sanitized, hashed, or encrypted":
  "Session identification values (consider replacing with a hashed value if needed to track session specific events)", "Access tokens",
  "Sensitive personal data and some forms of personally identifiable information (PII)", "Authentication passwords",
  "Database connection strings", "Encryption keys and other primary secrets", "Bank account or payment card holder data".
- Verification section: "Ensure the logging is working correctly and as specified"; "verify that test values placed in sensitive URL
  components and form fields are absent"; "Ensure logging is implemented and enabled during application security, fuzz, penetration, and performance testing".
- Relevance: OWASP supports both halves of the rule. Logging must be shown to work (the non-vacuous assertion), and planted test values must be shown absent (the negative assertion).

## 2. Spring Boot OutputCaptureExtension
URL: https://docs.spring.io/spring-boot/reference/testing/test-utilities.html (verified 2026-12-06; the page shows 4.2.0 API links)
- "`OutputCaptureExtension` is a JUnit `Extension` that you can use to capture `System.out` and `System.err` output. To use it, add
  `@ExtendWith(OutputCaptureExtension.class)` and inject `CapturedOutput` as an argument to your test class constructor or test method".
URL: https://docs.spring.io/spring-boot/api/java/org/springframework/boot/test/system/OutputCaptureExtension.html (verified 2026-12-06)
- "This extension provides parameter resolution for a `CapturedOutput` instance which can be used to assert that the correct output was written."
- Caveat: "To ensure that their output can be captured, Java Util Logging (JUL) and Log4j2 require additional configuration." For Log4j2, "set the
  `follow` attribute of the console appender to `true`". For JUL, call `LogManager.getLogManager().readConfiguration()` in `@AfterEach`.
  The page says nothing about Logback, the Spring Boot default. Capture only sees console output, so a file-only appender would not be captured.

## 3. Testcontainers (real DB instead of mocks or in-memory DBs)
URL: https://testcontainers.com/ (verified 2026-12-06)
- "No more need for mocks or complicated environment configurations."
- "Use a containerized instance of your database to test your data access layer code for complete compatibility".
URL: https://java.testcontainers.org/modules/databases/ (verified 2026-12-06)
- Use it "Instead of H2 database for DAO unit tests that depend on database features that H2 doesn't emulate."
- "Testcontainers is not as performant as H2, but does give you the benefit of 100% database compatibility".
- Counterweight: "make good use of mocks for components higher up the stack." This supports limiting real-DB log tests to the paths that touch the driver and ORM.

## 4. PostgreSQL JDBC `logServerErrorDetail`
- https://jdbc.postgresql.org/documentation/use/ did **not render**. WebFetch reported: "Unable to verify if domain jdbc.postgresql.org is safe to fetch."
- Fallback primary source: the pgjdbc project README, https://github.com/pgjdbc/pgjdbc/blob/master/README.md (verified 2026-12-06).
  Default: `true`. The README says: "Allows server error detail (such as sql statements and values) to be logged and passed on in exceptions."
  "Setting to false will mask these errors so they won't be exposed to users, or logs."
- Relevance: the leak comes from the default driver configuration. It only shows up when the real driver handles a real server error, so a mocked `DataIntegrityViolationException` cannot reproduce it.

## 5. Flutter / Dart log capture
- debugPrint, https://api.flutter.dev/flutter/foundation/debugPrint.html (verified 2026-12-06): declared as
  "DebugPrintCallback debugPrint = debugPrintThrottled;" (a top-level getter/setter pair). The page itself does not say it can be overridden.
- DebugPrintCallback, https://api.flutter.dev/flutter/foundation/DebugPrintCallback.html (verified 2026-12-06): "The implementation of this
  function can be replaced by setting the debugPrint variable to a new implementation" and "For example, flutter_test does this."
  Implication: a test can save `debugPrint`, replace it with a collector, and restore it in `tearDown`. flutter_test also swaps it itself.
- ZoneSpecification, https://api.dart.dev/stable/dart-async/ZoneSpecification-class.html (verified 2026-12-06): "A parameter object with custom
  zone function handlers for Zone.fork."; print: "A custom Zone.print implementation for a new zone." This intercepts `print()` only.
- runZoned, https://api.dart.dev/stable/dart-async/runZoned.html (verified 2026-12-06): "Runs `body` in its own zone." "Creates a new zone using
  [Zone.fork] based on `zoneSpecification` and `zoneValues`". The page's own example uses a `print` handler to censor a secret.
- dart:developer log, https://api.dart.dev/stable/dart-developer/log.html (verified 2026-12-06): "Emit a log event, which can can viewed using
  the DevTools Logging view." The page does not say whether print zones capture `log()`. Do not assume a print-zone capture sees `log()` output.
- dio LogInterceptor, https://pub.dev/documentation/dio/latest/dio/LogInterceptor-class.html (verified 2026-12-06): constructor defaults
  "LogInterceptor({bool request = true, bool requestUrl = true, bool requestHeader = true," "bool requestBody = false, bool responseUrl = true,
  bool responseHeader = true," "bool responseBody = false, bool error = true, void logPrint([Object object]) = _debugPrint})".
  "It should be the last interceptor added, otherwise modifications by following interceptors will not be logged."
  logPrint: "Log printer; defaults print log to console. In flutter, you'd better use debugPrint." The page has no warning about sensitive data.
  Implication: by default `requestHeader` and `responseHeader` are **true**, so `Authorization: Bearer ...` is logged unless they are disabled.

## Local repo evidence
- `backend/src/test/java/com/omar/voxa/auth/DuplicateEmailIntegrationTest.java` already meets the proposed rule. It runs on real Postgres
  (`PostgresIntegrationTestBase`) with `@ExtendWith(OutputCaptureExtension.class)`. It asserts the event was logged
  (`contains("23505").contains(EMAIL_UNIQUE_INDEX)`, with the comment "so the assertions below are meaningful"), then asserts that the email,
  "Key (lower(email", "Failing row contains" and the hash are absent. It covers both the unique-violation and the CHECK-violation vectors.
  `factory/002-voxa-auth/retro.md:64` records the negative control: "both tests fail with the property forced back to `true`".
- The protection lives in `backend/src/main/resources/application.yml:23` (`logServerErrorDetail: false` under hikari `data-source-properties`).
- `AuthFlowIntegrationTest.java` and `config/JwtPropertiesValidationTest.java` also use `CapturedOutput`.
- Mobile: `mobile/test/data/api/dio_logging_test.dart` drives login, a 401, a refresh and a replay through the real `DioFactory` interceptor chain
  (a `StubAdapter` stands in for the network). It asserts `contains('*** Request ***')` (logging is on), then checks that the password, tokens,
  'Bearer', 'eyJ' and body keys are absent. Nothing under mobile/test uses `debugPrint` override or `ZoneSpecification`.
- **Gap**: the test injects `logPrint`. `mobile/lib/data/api/dio_factory.dart:67-84` has two branches: production (`logPrint == null`) uses the
  default printer, and tests use the injected printer. The test only exercises the injected branch, not the exact production construction.
  The header and body flags are shared `const`s, which limits the risk. Overriding `debugPrint` in the test would cover the default printer too.
  The repo records no negative control for the mobile test.

## Retro pattern (why this rule)
- `factory/002-voxa-auth/retro.md:78-90`, D1: the email reached the ERROR log through pgjdbc DETAIL and Hibernate `SqlExceptionHelper`. Root cause
  (line 90): "never log X" was verified only by grepping logs from flows that did not exercise error paths, and by mocked unit tests. Line 85:
  "A mock cannot show what the driver and ORM log."
- `factory/001-voxa-scaffold/retro.md:27,38,154`: debug `LogInterceptor` body logging was flagged as a future credential leak. This is the same
  class of problem: a library default logs sensitive data.
- Evidence count: 2 jobs (001 and 002), so the recurrence threshold is met.

## Gaps vs knowledge base (for curator)
- The rule should name the capture mechanism per stack. Backend: `OutputCaptureExtension` (console appenders only; JUL and Log4j2 need extra config).
  Flutter: override `debugPrint` or a `print` zone. `dart:developer` `log()` is not covered by either according to the docs.
- The rule should require the error paths (constraint violations, 401s, refresh) to be exercised, not only happy paths.
- Library defaults that log sensitive data, cited above: pgjdbc `logServerErrorDetail` (default true) and dio `requestHeader`/`responseHeader` (default true).
