-- Stage 8 (security review): per-email login lockout state, shared by login and account deletion. Forward-only.
-- Keyed on SHA-256 of the normalised submitted email, for every email whether or not an account exists, so known and
-- unknown emails behave identically (no enumeration) and no email is stored in clear here. There is no foreign key:
-- most rows belong to no account. An attempt is reserved (counted as a failure) by one atomic upsert before the
-- password is checked; a success deletes the row. Rows whose window and lock have expired are deleted by a scheduled
-- cleanup; how many rows random emails can create is bounded by the per-IP attempt limit.
CREATE TABLE login_failures (
    email_hash   bytea       NOT NULL,
    failures     integer     NOT NULL,
    window_start timestamptz NOT NULL,
    locked_until timestamptz,
    CONSTRAINT pk_login_failures PRIMARY KEY (email_hash),
    CONSTRAINT ck_login_failures_failures CHECK (failures >= 0),
    CONSTRAINT ck_login_failures_email_hash CHECK (octet_length(email_hash) = 32)
);

-- The cleanup scans by window start.
CREATE INDEX ix_login_failures_window_start ON login_failures (window_start);
