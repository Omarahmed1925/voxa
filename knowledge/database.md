# Database Best Practices

**Scope**: [db] [backend]

---

## Schema Design

- **Normalize schema to 3rd Normal Form**: Avoid data duplication; store related data once.
  - **Why**: Prevents inconsistencies; reduces storage; makes updates safer.
  - **Source(s)**: Database Normalization (https://en.wikipedia.org/wiki/Database_normalization), verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use appropriate data types**: BIGINT for IDs, VARCHAR for limited strings, TEXT for unlimited, DATE for dates, JSONB for semi-structured.
  - **Why**: Saves space; prevents invalid values; enables indexing and optimization.
  - **Source(s)**: PostgreSQL Data Types (https://www.postgresql.org/docs/current/datatype.html), verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Add constraints**: NOT NULL, UNIQUE, CHECK, FOREIGN KEY. Enforce at database level, not just application.
  - **Why**: Prevents invalid states; catches bugs early.
  - **Source(s)**: Database Constraints (https://www.postgresql.org/docs/current/ddl-constraints.html), verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Indexing

- **Index all columns used in WHERE clauses**: If a query filters on `status`, add an index on `(status)`.
  - **Why**: Prevents full table scans; query time stays linear as table grows.
  - **Source(s)**: Query Optimization (https://use-the-index-luke.com/), verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use composite indexes for multi-column queries**: For queries filtering on `(user_id, created_at)`, create a composite index.
  - **Why**: Single index satisfies the full query; more efficient than separate indexes.
  - **Source(s)**: Composite Indexes (https://www.postgresql.org/docs/current/indexes-multicolumn.html), verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Don't over-index**: Each index slows writes. Add indexes only for queries that run frequently.
  - **Why**: Balances read vs. write performance.
  - **Source(s)**: Index Best Practices, verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Migrations & Reversibility

- **Every schema change is a migration**: Never run raw SQL against production. Use migration tools (Alembic, Flyway, etc.).
  - **Why**: Provides version control, audit trail, and rollback capability.
  - **Source(s)**: Database Migrations (https://www.liquibase.org/), verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Migrations are reversible**: Write both `up()` and `down()` to roll back if needed.
  - **Why**: Mistakes can be undone; reduces risk of deployments.
  - **Source(s)**: Migration Best Practices, verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Test migrations on live-like data**: Run against a production copy to ensure they don't cause unexpected table locks or failures.
  - **Why**: Catches issues before they hit real users.
  - **Source(s)**: PostgreSQL Performance (https://wiki.postgresql.org/wiki/Performance_Optimization), verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Transactions & ACID

- **Use transactions for multi-step operations**: Wrap related queries in `BEGIN` / `COMMIT` or `ROLLBACK`.
  - **Why**: Ensures all-or-nothing semantics; prevents partial updates if one step fails.
  - **Source(s)**: ACID Transactions (https://www.postgresql.org/docs/current/tutorial-transactions.html), verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Avoid long-running transactions**: Keep them short; commit as soon as possible.
  - **Why**: Prevents table locks; reduces blocking for other queries.
  - **Source(s)**: Transaction Best Practices, verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Query Optimization

- **Never use `SELECT *`**: Only fetch columns you need.
  - **Why**: Reduces data transfer; uses fewer resources.
  - **Source(s)**: Query Best Practices, verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **No unbounded queries**: Always limit results (pagination) or use aggregations.
  - **Why**: Prevents loading millions of rows; keeps memory bounded.
  - **Source(s)**: Query Limits (backend-performance.md), verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use EXPLAIN to understand query plans**: For slow queries, run `EXPLAIN ANALYZE` to see if indexes are being used.
  - **Why**: Guides optimization; shows if indexes are effective.
  - **Source(s)**: PostgreSQL EXPLAIN (https://www.postgresql.org/docs/current/sql-explain.html), verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Backups & Recovery

- **Regular automated backups**: Daily full backups, hourly incremental. Test restores regularly.
  - **Why**: Protects against data loss; ensures recovery is possible.
  - **Source(s)**: PostgreSQL Backup (https://www.postgresql.org/docs/current/backup.html), verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Store backups offsite**: Don't store backups on the same server.
  - **Why**: Protects against total server failure.
  - **Source(s)**: Backup Best Practices, verified 2026-12-05
  - **Scope**: [db]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Data Privacy

- **Never store raw passwords**: Hash with bcrypt or similar. Never log them.
  - **Why**: If database is breached, passwords are still protected.
  - **Source(s)**: Password Hashing (https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html), verified 2026-12-05
  - **Scope**: [db] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Never log PII or sensitive data**: User emails, phone numbers, SSN, credit card numbers must never appear in logs. This includes driver/ORM error messages and the DB server log (see the two rules below). Verify with the log-capture test in security.md.
  - **Why**: Logs may be collected/shared; PII in logs is a compliance violation.
  - **Source(s)**: OWASP Logging Cheat Sheet (https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html), verified 2026-12-06
  - **Scope**: [db] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-06

- **Turn off SQL-driver error-detail propagation**: For PostgreSQL JDBC, set `logServerErrorDetail=false`. Set it where every environment picks it up, including tests (for example the connection pool's data-source properties), not only in a JDBC URL that tests replace. For other drivers, check the equivalent setting. Cover a unique violation and a CHECK violation with the log-capture test (security.md).
  - **Why**: pgjdbc defaults to `true` and copies the server DETAIL (key values, the failing row) into the exception message. ORMs can log that message at ERROR before the framework translates the exception.
  - **Source(s)**: pgjdbc README: "Allows server error detail (such as sql statements and values) to be logged and passed on in exceptions." "Setting to false will mask these errors so they won't be exposed to users, or logs." (https://github.com/pgjdbc/pgjdbc/blob/master/README.md), verified 2026-12-06
  - **Scope**: [db] [security]
  - **Added**: 2026-12-06
  - **Last verified**: 2026-12-06

- **Keep row values out of the DB server log**: On every PostgreSQL server whose log leaves the developer machine (shared, CI, managed), set `log_error_verbosity = terse`.
  - **Why**: At the default verbosity the server log prints `DETAIL` lines that contain key values. The driver setting above does not cover them.
  - **Source(s)**: PostgreSQL docs, Error Reporting and Logging, `log_error_verbosity`: "TERSE excludes the logging of DETAIL, HINT, QUERY, and CONTEXT error information." (https://www.postgresql.org/docs/current/runtime-config-logging.html), verified 2026-12-06
  - **Scope**: [db] [security]
  - **Added**: 2026-12-06
  - **Last verified**: 2026-12-06

- **Encrypt sensitive columns**: Use database-level encryption (PGCrypto, TDE) for PII.
  - **Why**: Protects even if database is stolen.
  - **Source(s)**: Database Encryption (https://www.postgresql.org/docs/current/pgcrypto.html), verified 2026-12-05
  - **Scope**: [db] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05
