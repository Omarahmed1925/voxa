VERDICT: PASS

### Round-1 findings: all resolved
- **MEDIUM log coverage: fixed.** `ChatLoggingIntegrationTest.java` runs the real `GeminiProvider`/`RestClient` against a JDK `HttpServer` stub through `voxa.gemini.base-url`, with `org=TRACE`, `org.springframework=DEBUG`, `org.hibernate=TRACE`. It plants content, reply and key sentinels and covers success + GET history (extract path) and 500 retried -> 400 = 502, where the stub's error bodies echo the prompt. It is not vacuous: it asserts `insert into messages`, `Gemini attempt 1 failed`, `AI provider error: http_400` and `Completed 201` appear. It also asserts the key reached the stub 3 times in the header only, and that each pinned logger is disabled. The negative controls in build.md are credible: each removed pin produces a specific named leak line. The test also found two leaks I had missed in round 1 (`ResourceRegistryStandardImpl`, `EntityPrinter`), and both are now pinned.
- **I ran it myself** (JDK 21 docker + Testcontainers): `ChatLoggingIntegrationTest` 1/1 and `ChatServiceTest` 12/12 pass. The captured output in the surefire XML has 0 sentinel occurrences. Spring MVC's DEBUG `Read`/`Writing [...]` lines do appear, but they print masked DTO `toString()`s (`ChatRequest[content=****]`, `AuthResponse[accessToken=****...]`), so the servlet request/response-body path is covered and safe.
- **LOW pins: fixed.** `application.yml:58-68` sets `orm.jdbc.extract: OFF`, `org.postgresql: INFO`, `resource.jdbc: INFO`, `EntityPrinter: OFF`. They sit in the common section, so later profiles cannot undo them without a deliberate override.
- **LOW Cf characters: fixed.** `ChatService.java:152` `[\p{Cf}&&[^‌‍]]` is removed before the Cc/whitespace pass. Tests cover RLO, ZWSP, BOM, isolates and a supplementary tag char (U+E0041), plus the all-invisible -> "New chat" case, and confirm ZWJ (emoji) and ZWNJ (Persian) are kept. The test source uses ASCII escapes only.
- **Rate limit: tracked.** README "Pending before release" now lists the per-user chat limit (stage 8, `DAILY_LIMIT_REACHED`) with its cost and thread-hold risk.

### Remaining observations (non-blocking, follow-up)
**LOW: Tomcat DEBUG is not pinned or tested.** The test sets `org.apache=INFO`. At DEBUG, Tomcat's `org.apache.coyote.http11.Http11InputBuffer` logs the raw received bytes ("Received [...]"): request line, headers including `Authorization: Bearer <JWT>`, and possibly the start of the body. This predates this job and applies to every endpoint.
- Fix (follow-up job): pin `org.apache.coyote.http11: INFO` in `application.yml` next to the other pins, and raise `org.apache` in the log-capture test.

**INFO:** `spring-boot-starter-webflux` (`pom.xml:44-48`) is on the classpath but `WebClient` is unused in `src/main`. There is no current leak path. If WebClient is adopted later, pin `org.springframework.web.reactive.function.client` and `reactor.netty` the same way.

No actuator dependency, no request-logging filter, and no `log-request-details` are present. The round-2 diff adds no secrets or new endpoints and introduces no new issue.
