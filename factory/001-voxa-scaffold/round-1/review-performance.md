VERDICT: PASS

# Performance Review - 001-voxa-scaffold, round 1

Scope: the stage-1 scaffold on branch `factory/001-voxa-scaffold` (`git diff main...HEAD`). I read the code only. I ran no builds and no profiling. The knowledge files are unverified seeds, so I cite them but judge each point on its merits.

## Findings (focus areas)

### Backend

- **Health endpoint does not touch the DB.** PASS.
  - `backend/src/main/java/com/omar/voxa/health/HealthController.java:41-43` builds `HealthResponse` from a constant, an injected `String`, and `Instant.now(clock)`. It has no repository, `DataSource`, or JPA dependency.
  - The comment at line 32 explains why.
  - Spring Security's default headers stay on (`SecurityConfig.java:16-25` does not disable `headers()`), so the response carries `Cache-Control: no-cache, no-store`. That is correct for a liveness probe, which should never be cached.
- **Hikari pool defaults are sane.** PASS.
  - `application.yml` has no `spring.datasource.hikari.*` keys, so Boot's HikariCP defaults apply: max pool 10, connectionTimeout 30 s, maxLifetime 30 min, idleTimeout 10 min.
  - Postgres' default `max_connections` is 100, so a 10-connection pool is fine for one instance.
  - This matches spec §8 ("Boot's default HikariCP. No tuning in stage 1") and the rules "Use connection pooling" and "Set connection timeouts" (`knowledge/backend-performance.md:120-133`).
  - Note: Hikari's `idleTimeout` only applies when `minimumIdle < maximumPoolSize`. With the defaults the pool stays fixed at 10, which is fine here.
- **`spring.jpa.open-in-view: false`** (`application.yml:9`). Good. Request threads won't hold a connection across view rendering, which matters for the stage-6 SSE streams.
- **Dockerfile.** PASS.
  - Multi-stage build: `backend/Dockerfile:4` uses `maven:3.9-eclipse-temurin-21` to build, and `:16` uses `eclipse-temurin:21-jre` at runtime, so the runtime image has no JDK or Maven.
  - Dependencies sit in their own cached layer: `COPY pom.xml` then `dependency:go-offline` (`:8-9`) come before `COPY src` (`:11`). Source-only edits reuse the dependency layer.
  - `backend/.dockerignore` excludes `target/`, IDE folders, and `uploads/`, which keeps the build context small.
- **JVM container settings.** Acceptable for stage 1. The current Temurin 21 JRE is container-aware by default: it reads cgroup CPU and memory limits, so no flags are needed to run correctly. See note N2 for production sizing.
- **Compose healthcheck is not too aggressive.** PASS.
  - `docker-compose.yml:19-25`: `pg_isready` every 5 s, 5 s timeout, 10 retries, `start_period: 10s`.
  - `pg_isready` is a cheap connect probe, and a 5 s interval adds no real load. Ten retries give up to about 60 s of grace on first init, which covers `initdb` on a fresh volume.
  - `depends_on: condition: service_healthy` (`:31-33`) stops the backend from starting before the DB accepts connections, so Flyway doesn't burn startup retries.

### Mobile

- **Dio timeouts are set and sensible.** PASS.
  - `mobile/lib/data/api/dio_factory.dart:8,14-15` sets 20 s connect and receive timeouts, as spec §4.3 requires.
  - With the backend down, a refused connection fails at once, so the user isn't stuck for 20 s. The paused-backend case hit the 20 s receive timeout and showed the timeout message (build.md, AC3 step 4).
  - Each Dio is closed on provider dispose (`core/di/providers.dart:17`).
  - `LogInterceptor` runs only when `kDebugMode` (`dio_factory.dart:23`), so release builds don't pay for body logging.
- **No heavy init in `main()`.** PASS.
  - `mobile/lib/main.dart:5-7` only calls `runApp(ProviderScope(...))`. It has no `await`, no `WidgetsFlutterBinding` work, and no plugin init before the first frame.
  - Providers are lazy: Dio is created the first time the splash reads the use case.
  - `AppTheme.light`/`dark` are `static final` (`core/theme/app_theme.dart:10-11`), so each theme is built once, not on every rebuild.
  - This satisfies the rule "App startup: avoid heavy init in main()" (`knowledge/flutter-conventions.md:86-91`).
- **No unnecessary rebuilds in the splash.** PASS.
  - `SplashScreen` is a `ConsumerWidget` that watches only `splashViewModelProvider` (`presentation/screens/splash_screen.dart:16`). It rebuilds only on loading, data, or error transitions.
  - The state views are `const`/`StatelessWidget` private widgets (`:63-134`). The spinner and `SizedBox` are `const`.
  - `VoxaApp` watches `appRouterProvider` (`app.dart:17`). That provider never changes after creation, so it doesn't trigger a rebuild loop.
  - Auto-retry is off (`splash_view_model.dart:32`), so a failing backend doesn't cause background re-fetches and rebuilds.
  - Retry can't be double-fired: the button is replaced by the loading view as soon as `AsyncLoading` is emitted (`splash_view_model.dart:14`).
  - This meets the rules "Emit only on meaningful change" and "Jank prevention" (`knowledge/flutter-conventions.md:43-47, 93-98`).
- **Bundle size impact.** Negligible. The only runtime packages are `dio`, `flutter_riverpod`, and `go_router` (`mobile/pubspec.yaml:15-17`), and `cupertino_icons` was removed.

### CI (build-time performance)
- The Maven repo is cached, keyed on the `pom.xml` hash (`.github/workflows/ci.yml:27-32`).
- The Flutter SDK cache is on (`:51`).
- `concurrency` with `cancel-in-progress: true` cancels superseded runs (`:10-12`).

## Notes (not blocking; later stages)

- **N1 - Runtime image layering (stage 9 / deploy).** `Dockerfile:24` copies a single fat `app.jar`. Every code change rebuilds and ships the whole jar, about 60-80 MB with web, webflux, JPA, and springdoc. Boot 3.5 supports `java -Djarmode=tools -jar app.jar extract --layers --launcher`. Copying the `dependencies/`, `spring-boot-loader/`, `snapshot-dependencies/`, and `application/` layers separately would make code-only pushes ship only the small application layer. Optional extras:
  - a BuildKit cache mount (`RUN --mount=type=cache,target=/root/.m2 ...`) so a `pom.xml` change doesn't re-download every dependency
  - CDS/AOT cache for faster cold start
- **N2 - JVM heap in containers (before deployment).** No `-XX:MaxRAMPercentage` is set and compose sets no memory limit. The JVM defaults to 25% of the container or VM memory for the heap, which is conservative for a single-process container. When a memory limit is set for deployment, add `JAVA_TOOL_OPTIONS=-XX:MaxRAMPercentage=75` (or similar) in compose or the Dockerfile `ENV`.
- **N3 - `dependency:go-offline` is incomplete.** It does not resolve every plugin dependency (e.g. surefire providers, repackage internals). A few artifacts may still download in the `package` layer on a source-only change. This is minor. A BuildKit cache mount (N1) fixes it.
- **N4 - Backend has no compose healthcheck.** Actuator is out of scope for stage 1 (spec §7), and nothing depends on the backend being healthy, so this is fine now. When a service is added in front of it, add a healthcheck on `/api/v1/health` with a modest interval (>= 10 s) and a `start_period` that covers JVM and Flyway startup.
- **N5 - Health-check timeout on the splash (stage 2).** 20 s connect/receive is the global default the spec requires. For the startup token check in stage 2, consider a shorter per-request timeout (`Options(receiveTimeout: ...)`, about 5-10 s) so a hung backend doesn't hold the user on the splash for 20 s. Uploads (stage 7) will need `sendTimeout` set explicitly, because it is unset today (fine for GET-only).
- **N6 - `spring-boot-starter-webflux` on the classpath** (`pom.xml:43-46`). The spec mandates it for the later WebClient. It adds Reactor/Netty jars to the image and a little classpath scanning at startup. Spring MVC still serves requests. No action needed.
- **N7 - Response compression / HTTP caching (stage 3+).** `server.compression.enabled` is not set. That doesn't matter for a roughly 70-byte health body. Revisit when the list endpoints (conversations, messages, gallery) land. Exclude `text/event-stream` from compression for stage-6 SSE. Add `Cache-Control`/ETag for `/images/{id}` in stage 7 (`knowledge/backend-performance.md:9-28`).
- **N8 - Pagination / N+1 / background jobs.** Not applicable: stage 1 has no list endpoints, entities, or slow work. These apply from stage 3 (conversations) and stage 7 (image generation off the request thread) (`knowledge/backend-performance.md:34-53, 59-71, 102-114`).

## Applied Rules
- [backend] Use connection pooling for databases; set connection timeouts (`knowledge/backend-performance.md:120-133`): Hikari defaults accepted for stage 1, per spec §8.
- [backend] Set HTTP Cache-Control appropriately (`knowledge/backend-performance.md:9-14`): the health endpoint gets Security's default `no-store`.
- [backend] Paginate all list endpoints; eager loading against N+1; background jobs (`knowledge/backend-performance.md:34-114`): N/A in stage 1 (N8).
- [flutter] App startup: avoid heavy init in main() (`knowledge/flutter-conventions.md:86-91`): satisfied.
- [flutter] Emit only on meaningful change; jank prevention (`knowledge/flutter-conventions.md:43-47, 93-98`): satisfied.
- [flutter] Image optimization; list virtualization (`knowledge/flutter-conventions.md:100-112`): N/A in stage 1.

## Recommendation
Merge as is from a performance standpoint. Carry N1/N2 into the deployment stage, N5 into stage 2, and N7/N8 into stages 3, 6, and 7.
