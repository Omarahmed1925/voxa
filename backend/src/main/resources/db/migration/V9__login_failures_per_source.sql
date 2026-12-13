-- Stage 9 (security review MEDIUM, targeted lockout DoS). Forward-only.
-- login_failures rows are now keyed on (email, source_hash), where source_hash is an HMAC-SHA-256 under a server-side
-- key (no address is stored in clear) of one of:
--   * a client source (an IPv4 address or an IPv6 /64): its failures lock only that (email, source) pair;
--   * a client network (an IPv4 /24 or an IPv6 /48): bounds the guesses of one network, and its first attempt in a
--     window counts once toward the per-email ceiling;
--   * a fixed keyed value: the per-email total, where every attempt from any source counts;
--   * nothing (empty): the per-email networks row, whose count is the number of distinct networks that tried the
--     email in the window. The existing V8 rows become these (a lock they hold keeps its meaning).
ALTER TABLE login_failures ADD COLUMN source_hash bytea NOT NULL DEFAULT '\x'::bytea;

ALTER TABLE login_failures DROP CONSTRAINT pk_login_failures;
ALTER TABLE login_failures ADD CONSTRAINT pk_login_failures PRIMARY KEY (email_hash, source_hash);
ALTER TABLE login_failures ADD CONSTRAINT ck_login_failures_source_hash
    CHECK (octet_length(source_hash) IN (0, 32));

-- Known-good sources: a successful login from a source remembers it for that email (at most 5 per email, the oldest
-- dropped; expired after 30 days by the scheduled cleanup). A known-good source with no recent failures of its own
-- may log in while the network or per-email lock holds. Keyed on HMACs only; no foreign key, like login_failures.
CREATE TABLE login_known_sources (
    email_hash      bytea       NOT NULL,
    source_hash     bytea       NOT NULL,
    last_success_at timestamptz NOT NULL,
    CONSTRAINT pk_login_known_sources PRIMARY KEY (email_hash, source_hash),
    CONSTRAINT ck_login_known_sources_email_hash CHECK (octet_length(email_hash) = 32),
    CONSTRAINT ck_login_known_sources_source_hash CHECK (octet_length(source_hash) = 32)
);

-- The cleanup deletes expired rows by age.
CREATE INDEX ix_login_known_sources_last_success_at ON login_known_sources (last_success_at);
