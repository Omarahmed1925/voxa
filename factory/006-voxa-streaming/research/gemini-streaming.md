# Research: Gemini streaming over SSE, end to end (job 006-voxa-streaming)
All sources accessed 2026-12-07. Builds on factory/004-voxa-chat/research/gemini-api.md (endpoint, auth, body, errors, finishReason list, fixtures); not repeated here.

## 1. Gemini `streamGenerateContent?alt=sse`  (src: aistudio.google.com/api-reference/generate-content/stream-generate-content; /docs/text-generation?generate-content=true#streaming-responses)
- `POST https://generativelanguage.googleapis.com/v1beta/models/{model}:streamGenerateContent?alt=sse`. The request body is the same GenerateContentRequest as generateContent. The guide's curl uses the `x-goog-api-key` header, `?alt=sse` and `--no-buffer`. Each chunk is a partial `GenerateContentResponse`: "receive `GenerateContentResponse` instances incrementally".
- The docs show **no sample SSE output** and do not say which chunk carries finishReason or usageMetadata. Candidate.finishReason: "If empty, the model has not stopped generating tokens." New value: `CONTINUATION` ("reached the per-request token limit", resumable with `continuationToken`). Treat it as a normal end; don't implement continuation.
- Wire framing comes from Google's official SDK, js-genai `src/_api_client.ts` (raw.githubusercontent.com/googleapis/js-genai/main):
  - Events are split on `'\n\n'`, `'\r\r'` or `'\r\n\r\n'`. Only events starting with `data:` are parsed. There is no `event:` name and no `[DONE]` sentinel: the stream ends when the HTTP body closes.
  - Non-OK HTTP status is checked **before** the stream is read (`throwErrorIfNotOK`). So 429/4xx/5xx arrive as an ordinary JSON `{"error":...}` body, not SSE, and the existing GeminiProvider mapping still applies.
  - **Errors can also arrive mid-stream as a data chunk**: `throwIfStreamErrorChunk` checks each parsed `data:` payload for `error.code` in 400..599 and throws ApiError. Handle a `{"error":{code,message,status}}` chunk after text has already been sent.
  - The SDK retries 408/429/500/502/503/504 only on the initial call, never mid-stream.
- Safety and finish handling (inference from the fields): a SAFETY or other non-STOP finishReason can arrive on a later chunk after partial text has been streamed. promptFeedback.blockReason means a 200 response with no candidates, which can be the first and only chunk. Usage: keep the last non-null `usageMetadata` seen. Third-party docs show it on every chunk, so don't assume it appears only at the end.
- The Interactions API (`/v1beta/interactions`) has its own streaming and is out of scope. Stay on generateContent, as in job 004.

## 2. Server: Spring MVC (servlet) with webflux on the classpath  (src: docs.spring.io/spring-framework/reference/web/webmvc/mvc-ann-async.html; spring-boot/reference/features/task-execution-and-scheduling.html; webflux-webclient/client-builder.html)
- MVC supports both `SseEmitter` and returning `Flux<ServerSentEvent>`: "Applications can also return `Flux<ServerSentEvent>`". For Flux, writes "are still blocking and are run on a separate thread through the configured `AsyncTaskExecutor`". Boot wires its `applicationTaskExecutor` to "Asynchronous request handling in Spring MVC": 8 core threads by default, or a virtual-thread `SimpleAsyncTaskExecutor` when `spring.threads.virtual.enabled=true`. Virtual threads are not set in application.yml today.
- Timeouts: "The default timeout value for async requests depends on the underlying Servlet container". Set it explicitly with `new SseEmitter(ms)` or Boot's `spring.mvc.async.request-timeout`.
- Disconnects: "The Servlet API does not provide any notification when a remote client goes away... the write fails if the client has disconnected". Send periodic comment heartbeats. On an IOException from `send`, do NOT call `complete`/`completeWithError`, because the container does that. Cancel the upstream Gemini read on disconnect so you stop paying for tokens.
- **Current RestClient cannot stream with the existing factory.** In Spring 6.2 `JdkClientHttpRequest`, the read timeout is one deadline that "covers the whole time until the response body's stream is closed". After 30 s it closes the body mid-stream. Streaming needs an idle (per-chunk) timeout plus a total cap.
  - Option A: RestClient `.exchange((req,res) -> read res.getBody() line by line)`, with no factory read timeout, a watchdog and a dedicated or virtual thread per stream.
  - Option B (fits the deps): WebClient (Reactor Netty is on the classpath via starter-webflux) `.retrieve().bodyToFlux(new ParameterizedTypeReference<ServerSentEvent<String>>(){})`, plus `Flux.timeout(idle)` and `take(Duration)`. Cancelling the subscription (client gone) closes the upstream connection.
  - Connect timeout: `ChannelOption.CONNECT_TIMEOUT_MILLIS`. The exact semantics of `responseTimeout` were not verified, so don't rely on it as the idle timeout.
- No JDBC during the stream: keep job 004's 3-step pattern (read tx, then stream with no tx, then write tx). `open-in-view: false` is already set. Do the final write tx off the Netty event loop (a blocking call), e.g. on the emitter's or async executor's thread or `publishOn(Schedulers.boundedElastic())`.
- **Spring Security async dispatch** (src: docs.spring.io/spring-security/reference/servlet/authorization/authorize-http-requests.html; .../authentication/persistence.html):
  - "The `AuthorizationFilter` runs not just on every request, but on every dispatch", and an async result triggers an `ASYNC` dispatch.
  - `SecurityContextHolderFilter` "only loads" the context and "it is required that the `SecurityContext` is explicitly saved". Our `JwtAuthenticationFilter` only sets the holder (no `saveContext`), and `OncePerRequestFilter` skips async dispatches by default. Inference: the ASYNC dispatch would be unauthenticated, giving a 401 or "response already committed" at stream end.
  - Fix one way: `.dispatcherTypeMatchers(DispatcherType.ASYNC, DispatcherType.ERROR).permitAll()`, since the REQUEST dispatch was already authorized, or save the context to a `RequestAttributeSecurityContextRepository`. Cover it with a MockMvc `asyncDispatch` test.

## 3. Flutter: dio stream  (src: pub.dev/packages/dio; raw.githubusercontent.com/cfug/dio/main/dio/lib/src/transformers/sync_transformer.dart; html.spec.whatwg.org/multipage/server-sent-events.html)
- dio 5.11.1 (flutter.cn, verified publisher, 160 points; the app already pins ^5.11.1): `Options(responseType: ResponseType.stream)` returns `ResponseBody`, read from `.stream`.
- Parse with `utf8.decoder` then `LineSplitter`. Per the SSE spec, lines end with CRLF, LF or CR; lines starting with `:` are comments; one space after the colon is stripped; `data` lines are joined with LF; a blank line dispatches the event. Use `CancelToken.cancel()` when the screen is disposed or the user taps stop. This closes the socket, and the server sees the disconnect on its next write.
- **Pitfall in our interceptors:** for the stream type, `transformResponse` does `if (responseType == ResponseType.stream) { return responseBody; }` regardless of status. On a 401/429 the `err.response.data` is therefore a `ResponseBody`, not JSON.
  - `AuthInterceptor.onError` calls `ErrorInterceptor.errorCode(data)`, which would miss TOKEN_EXPIRED and **end the session**.
  - Fix: materialise the (small) error body to JSON before these interceptors see it, or open the stream with a fresh token.
  - Mark the call `sameSessionReplayOnly`. Never replay after any bytes have been received.
- Packages, all using `package:http` and so bypassing our dio auth/refresh and error interceptors:
  - eventflux 3.0.2 (gokula.dev verified, 160 points, published about 2 months ago, POST plus headers). Its auto-reconnect is opt-in, and reconnecting a chat POST would duplicate the message and the cost.
  - flutter_client_sse 2.0.3 (verified, 150 points, last release about 2 years ago, effectively stale).
  - Prefer plain dio.

## 4. Pitfalls
- Proxies: nginx buffers unless the response sends `X-Accel-Buffering: no`. nginx's `proxy_read_timeout` defaults to 60 s "between two successive read operations", so heartbeats under that also keep proxies alive. The SSE spec suggests a comment "every 15 seconds or so". Also send `Cache-Control: no-cache` (inference). There is no proxy in docker-compose today, but add the header anyway.
- Compression: Boot `server.compression` is off by default, and its default mime list excludes `text/event-stream` (not re-verified). Never gzip SSE, because it buffers.
- Android emulator: the host is `10.0.2.2`, nothing specific to streaming. Test on a real device over Wi-Fi, because proxies and VPNs buffer. Flutter web: dio's stream on the browser adapter is not covered by the README (unverified), so test on native only.

## Gaps / unverified
No official sample SSE body. Which chunk carries finishReason and usage is unconfirmed. Reactor Netty `responseTimeout` semantics and Boot's compression mime default were not re-checked.

## Recommendation
Use MVC `SseEmitter` (or `Flux<ServerSentEvent>`) over WebClient + `bodyToFlux(ServerSentEvent<String>)`, with an idle timeout (e.g. 20 s) and a total cap. Emit our own events (`delta`, `done` with message ids, `error` with ErrorCode) and a heartbeat comment about every 15 s. Make the error event cover the mid-stream Gemini `error` chunk and a non-STOP finish. Persist only on clean completion; whether to persist partial text on disconnect is a spec decision. Permit ASYNC dispatch. On mobile, use dio plus a hand-written parser and CancelToken, and fix the error-body handling for stream responses in the interceptors.
