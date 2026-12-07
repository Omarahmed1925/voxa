VERDICT: CHANGES

### Findings

**MEDIUM: the "never logged" checks for the HTTP client and SQL bind loggers are vacuous, and no negative control is recorded (spec AC 9, test strategy; knowledge/security.md log-capture rule)**
- `ChatFlowIntegrationTest.java:46-51` uses `@MockBean AiProvider`, so `GeminiProvider`/`RestClient` never run in the captured flow, and the planted `voxa.gemini.api-key` sentinel never travels. The test also turns on only `org.hibernate.SQL=DEBUG`, which never prints bind values. Nothing raises `org.hibernate.orm.jdbc.bind` or `org.springframework.web.client` above the levels pinned in `application.yml`, so the test does not exercise those pins.
- `GeminiProviderTest.java:196-207` builds the provider without the Spring logging config and at default levels. Spring 6.2's `DefaultRestClient` logs `Writing [<body>]` at DEBUG (checked in spring-web 6.2.15), which would print the start of the request JSON. This test would not catch that.
- Only the pins at `application.yml:1238-1246` stop this today (`org.springframework.web.client: INFO`, bind `OFF`). No test shows that they hold when a parent logger is raised.
- Fix: add a `@SpringBootTest` on Testcontainers that uses the real `GeminiProvider` pointed at a local `HttpServer` through `voxa.gemini.base-url`. Set `logging.level.org.springframework=DEBUG` and `logging.level.org.hibernate=TRACE`, plant sentinels for the content, the reply and the key, and include a 4xx/5xx path. Assert that something was logged, for example the `insert into messages` SQL line and `Gemini attempt 1 failed`. Then assert that every sentinel is absent. In build.md, record the negative control: the test fails when the two yml pins are removed.

**LOW: extracted values are not pinned (`application.yml:1240-1246`)**
- At TRACE, Hibernate 6 logs the column values it reads under `org.hibernate.orm.jdbc.extract`, so history reads would log message content. At FINEST, pgjdbc (`org.postgresql`) logs bind parameters.
- Fix: also set `org.hibernate.orm.jdbc.extract: OFF` and `org.postgresql: INFO`, and cover both in the test above.

**LOW: invisible format characters are accepted (`MessageRules.java:1105`, `ChatService.autoTitle` at `ChatService.java:817`)**
- `\P{Cc}` lets through Cf characters such as U+202E (right-to-left override) and zero-width characters. They end up in stored content and in the auto-title. The impact is limited to the user's own data.
- Fix: strip `\p{Cf}` from the auto-title, except ZWJ/ZWNJ, which emoji and some scripts need. Optionally reject bidi overrides in content.

**LOW (reminder, out of scope here): no per-user limit on `POST /chat`.** Each request can hold a server thread for about 61 s and costs a paid upstream call. Stage 8 (`DAILY_LIMIT_REACHED`) has to land before any public deployment. Track it in README "Pending before release".

### Checked, no issue found
- The key goes only in the `x-goog-api-key` header (test asserts that the URL and query are clean). It is masked in `AiProperties.toString`.
- Startup without a key works; the provider WARNs once without any values.
- `mobile/` contains no key and no Gemini host.
- Error bodies come only from the enum, so no upstream text, prompt or reply.
- Owner scoping runs before any message query, and unknown and foreign ids give the identical 404 on GET and POST. A foreign `before` cursor answers 400.
- The persona is fixed in `systemInstruction`. User text only goes into user-role turns, with no tools or actions, and replies render as plain `SelectableText`.
- `@Profile("dev-fake-ai & !prod")` is correct.
- Stale chat POSTs are replayed only within the same session, with tests for both directions.
- Fixtures and evidence contain no real keys.
