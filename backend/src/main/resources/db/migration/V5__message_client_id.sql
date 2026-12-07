-- Stage 6: idempotent chat retries. Forward-only: never edit after it has been applied; fix forward with V6+.
-- The client generates one UUID per send and reuses it on Retry. Only the USER row of a turn stores it; assistant rows
-- and rows written before V5 keep NULL. A completed turn with the same (conversation, id) is returned instead of
-- calling the AI again; the unique index also turns a concurrent duplicate into a constraint error the service
-- answers with the stored turn.
ALTER TABLE messages ADD COLUMN client_message_id uuid NULL;
-- Partial: NULLs (every assistant row) never take index space. Adding a nullable column without a default is a
-- metadata-only change; the index build scans messages once.
CREATE UNIQUE INDEX ux_messages_conversation_client_message
    ON messages (conversation_id, client_message_id)
    WHERE client_message_id IS NOT NULL;
