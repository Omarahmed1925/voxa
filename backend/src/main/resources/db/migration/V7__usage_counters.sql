-- Stage 8: daily usage counters. Forward-only: never edit after it has been applied; fix forward with V8+.
-- One row per user per UTC day, created by the first counted call of the day (GET /me/usage never creates one).
-- A call reserves one unit with an atomic conditional upsert before the AI call and gives it back when the call does
-- not succeed, so the limit holds under concurrency (no read-then-write).
CREATE TABLE usage_counters (
    user_id     uuid    NOT NULL,
    day         date    NOT NULL,                            -- UTC date of the server clock
    chat_count  integer NOT NULL DEFAULT 0,
    image_count integer NOT NULL DEFAULT 0,
    CONSTRAINT pk_usage_counters PRIMARY KEY (user_id, day),
    -- Account deletion removes the counters with the user.
    CONSTRAINT fk_usage_counters_user_id FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT ck_usage_counters_chat_count CHECK (chat_count >= 0),
    CONSTRAINT ck_usage_counters_image_count CHECK (image_count >= 0)
);
