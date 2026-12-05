VERDICT: PASS

# Database Review - 001-voxa-scaffold, round 1

Scope: stage 1. No domain tables, entities, repositories, or queries exist yet. `git grep` for `@Entity`, `@Query`, `EntityManager`, `JdbcTemplate`, `createNativeQuery`, and `@Transactional` under `backend/` finds nothing. So this review covers the migration baseline, Flyway/JPA config, datasource and secret handling, the compose Postgres service, and logging.

The knowledge-base rules below are cited from unverified seed files and judged on substance.

## Findings

### Migration baseline - safe, does not block stage 2
- `backend/src/main/resources/db/migration/V1__baseline.sql:1-3`: comments only, no statements. build.md (e2e step 5) shows Flyway applied it on PostgreSQL 16.16 and `flyway_schema_history` returns `1 | baseline | t` (AC1d).
- It creates no objects and takes no locks, so stage 2 can add `V2__...` with no ordering or dependency issues.
- The file is stored as LF (`git ls-files --eol`: `i/lf w/lf`, enforced by `.gitattributes`). Flyway reads the file line by line for its checksum, so the checksum is stable across the Windows host, the Linux container, and CI.
- The comment at line 3 ("Never edit a migration after it has been applied") is correct and important. Even a comment edit changes the checksum and makes `validate` fail on every existing database.
- Flyway defaults in Boot 3.5 / Flyway 11 are safe and were not overridden: `clean-disabled=true`, `baseline-on-migrate=false` (a non-empty schema without history fails loudly instead of being silently baselined), `validate-on-migrate=true`, `out-of-order=false`.
- Rule "Migrations are reversible" (database.md:66): N/A for an empty baseline. Flyway Community has no undo, so stage 2 should use forward-fix migrations (see recommendations). Spec section 8 and build.md:229 already note this.

### ddl-auto / open-in-view - correct
- `application.yml:8-11`: `open-in-view: false` and `ddl-auto: validate` sit in the common document. Neither the `dev` (`:49-57`) nor the `prod` (`:60-68`) document overrides them, and there are no test resources (`backend/src/test/resources` does not exist). No profile ever uses `update`, `create`, or `create-drop`.
- Boot orders Flyway before the `EntityManagerFactory`, so `validate` always runs against the migrated schema.

### Flyway + Postgres 16 dependencies - correct
- `pom.xml:47-55`: Boot-managed `flyway-core` plus `flyway-database-postgresql`, which Flyway 10+ needs for Postgres. `pom.xml:56-60`: `postgresql` driver at `runtime` scope. All versions are managed by the Boot 3.5.16 parent, with no hand-pinned versions that could drift.

### Datasource config and secrets - correct
- dev, `application.yml:54-57`: host, port, name, and username have local defaults; `password: ${DB_PASSWORD}` has **no default**.
- prod, `application.yml:65-68`: every connection setting comes from env with no defaults.
- `git log -p main..HEAD` over `application.yml`, `docker-compose.yml`, and `.env.example` shows no password default was ever committed and later removed.
- `.env.example:9` holds a placeholder only (`change-me-local-only`), and `.env` is ignored (`.gitignore:2`).
- Compose (`docker-compose.yml:11-13, 38-41`) uses `${VAR:?...}` for the DB credentials, so a missing `.env` fails before any container starts.
- Rule: security.md:59 "Never commit secrets".

### Logging - no SQL or credentials logged
- There is no `spring.jpa.show-sql`, no `logging.level.org.hibernate.SQL`/`orm.jdbc.bind`, and no logback config. Bind parameters will never reach the logs.
- Flyway and Hikari log the JDBC URL and pool name only, never the password.
- build.md:204 shows a grep of the backend logs for both placeholder secrets returned 0 matches.
- Rule: security.md:66 "Never log passwords, tokens, API keys, or database credentials"; database.md:152 "Never log PII".

### Compose Postgres service - correct
- `docker-compose.yml:8`: `postgres:16-alpine`.
- `:19-25`: `pg_isready` healthcheck that uses `$$` so the container shell expands the variables.
- `:31-33`: backend `depends_on: condition: service_healthy`.
- `:17-18, 52-54`: named volume `pgdata` mounted at `/var/lib/postgresql/data`, which is the correct PGDATA parent for the 16 image. Data survives `docker compose down`; build.md:210 confirms the volume was kept.
- `:15-16`: the port is bound to `127.0.0.1` only. `POSTGRES_HOST_PORT` defaults to 5432 and only changes the host side, so in-network `DB_PORT=5432` (`:37`) stays correct.
- README.md:49 documents that `down -v` deletes the database volume.

### Connection pooling
- Boot's default HikariCP is used untuned (max pool size 10, 30 s connection timeout). That is fine for stage 1 and within Postgres's default `max_connections=100` (spec section 8, backend-performance.md "Connection pooling").
- The health endpoint does not touch the DB, so it cannot exhaust the pool.

## Observations (non-blocking)

**Low: "fails fast" on a missing env var is only partly true outside compose**
- Location: `application.yml:57`, `:60`, `:65-68`.
- Spring Boot's `Binder` resolves placeholders leniently: `PropertySourcesPlaceholdersResolver` uses `ignoreUnresolvablePlaceholders=true`. So if `DB_PASSWORD` (or `DB_HOST`/`DB_PORT`/`DB_NAME` in prod) is unset when the jar runs directly, the value is bound as the literal text `${DB_PASSWORD}` instead of raising "Could not resolve placeholder". I did not verify this at runtime in this review.
- Startup still fails, because Flyway connects at boot: prod gets an unparseable JDBC URL, dev gets a password-authentication error. But the error message does not name the missing variable, which contradicts the "fails fast" comment at `:60`. The compose path is unaffected because `${VAR:?}` catches it first.
- Fix, optional: in stage 2, add a `@Validated @ConfigurationProperties` class with `@NotBlank`, or a startup check. The same mechanism matters more for `voxa.jwt.secret: ${JWT_SECRET}` (`:28`): if a stage-2 `@ConfigurationProperties` class binds it while the variable is unset, the signing key would be the public literal `${JWT_SECRET}`. Handing this to the security reviewer and to the stage-2 spec.

**Low: no CI check runs the migrations**
- CI (`.github/workflows/ci.yml`) and all tests are `@WebMvcTest` only, per AC4d. A broken `V2__` or an entity/schema mismatch caught by `ddl-auto: validate` would only show up at `docker compose up`.
- Recommendation for stage 2, when the first real tables land: add one Flyway + JPA-validate test against real Postgres 16, either with Testcontainers or a `services: postgres:16-alpine` container in the CI backend job, instead of waiting for stage 9.

**Info: keep one image variant per volume**
- `postgres:16-alpine` uses musl collation, while the Debian `postgres:16` image uses glibc collation.
- Switching variants on an existing `pgdata` volume, or using a different variant in prod, can leave text indexes in the wrong sort order. That causes silent index corruption, especially for `UNIQUE(email)` in stage 2.
- Keep the same variant everywhere, or reindex after a switch.

**Info: stage-2 schema guidance (from database.md)**
- Use `timestamptz` for `Instant` fields and set `spring.jpa.properties.hibernate.jdbc.time_zone: UTC`.
- Use `bigint`/`uuid` keys, and add NOT NULL, UNIQUE, and FK constraints in the DB (database.md:16, :23).
- Index the FK and lookup columns that the real queries use (database.md:34, :48).
- Migrations are forward-only, with expand/contract for destructive changes, since Community Flyway has no undo (database.md:66).
- `CREATE INDEX CONCURRENTLY` cannot run inside Flyway's per-migration transaction, so give such migrations their own file with `executeInTransaction=false`.
- In prod, the app user should not be a superuser (security.md:41, least privilege). The docker image's `POSTGRES_USER` is a superuser, which is fine for local dev only.

**Info: backups**
- There is no backup strategy, which is acceptable for a local-only stage-1 stack with no user data.
- Before any deployment that holds user data: automated `pg_dump` or base backups stored off the host, plus a tested restore (database.md:127, :134).

## Applied Rules
- [db] Every schema change is a migration (knowledge/database.md:59): V1 baseline via Flyway; `ddl-auto: validate` in all profiles.
- [db] Migrations are reversible (knowledge/database.md:66): N/A for an empty baseline; forward-fix strategy recommended for stage 2.
- [db] Test migrations on live-like data (knowledge/database.md:73): V1 applied against real PG 16.16; CI migration test recommended from stage 2.
- [db] Never log PII or sensitive data (knowledge/database.md:152): no SQL or bind logging configured.
- [db] Regular automated backups / offsite (knowledge/database.md:127, :134): deferred; not applicable to a local dev stack.
- [security] Never commit secrets (knowledge/security.md:59): no password defaults in `application.yml`; placeholders only in `.env.example`; `.env` ignored.
- [security] Never log passwords/credentials (knowledge/security.md:66): verified via the build.md log grep and the config.
- [security] Parameterized queries (knowledge/security.md:9): N/A, no queries in stage 1.
- [security] Least privilege (knowledge/security.md:41): note for the prod DB user in a later stage.

## Recommendation
Approve stage 1 from the database side. No changes are needed for this round. Carry these into the stage-2 spec:
1. A validated config class so missing DB/JWT env vars fail fast with a clear message.
2. A Postgres-backed Flyway/JPA-validate test in CI.
3. `timestamptz` + UTC JDBC time zone, constraints, and indexes for `users`/`refresh_tokens`.
4. Pin one Postgres image variant across environments.
