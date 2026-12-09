VERDICT: PASS

No blocking issues. I read the code and tests but did not run them.

### Observations (non-blocking)

- LOW: `V6__images.sql` and `ImageFileCleanup.java`. Deleting a user cascades the `images` rows (`fk_images_user_id`) but not the files in storage.
  - No user-delete path exists in `main` today.
  - Fix: when account deletion is added, collect the user's storage keys first, as conversation delete does (database.md: cascades must not orphan external data).
- LOW: `ImageTurnService.store`. A crash between `storageService.store` and the DB commit leaves an orphan file.
  - The `catch` handles exceptions, not process death.
  - Fix: an optional periodic sweep of files with no `images.storage_key`. Not needed for this job.
- LOW: `ImageRepository.findBefore`. The `(createdAt = ? and id < ?)` form is correct and keyset-stable.
  - It may not use `ix_images_user_created` as a single row-comparison range scan.
  - It stays bounded by `user_id` and `Pageable`. Revisit only if a profile shows a problem.

### Checked and fine

- FKs: all three use `ON DELETE CASCADE`. Conversation delete removes messages and images. `uq_images_message_id` and `uq_images_storage_key` guard duplicates. Indexes cover Gallery paging (`user_id, created_at desc, id desc`) and the conversation FK.
- `ck_messages_image_url`: added `NOT VALID` then `VALIDATE`, so the lock is short. Pre-V6 rows are TEXT with NULL `image_url`, so validation passes. `v6AppliesOnTopOfExistingV5Data` covers this.
- Transactions: `ImageTurnService.generate` is not transactional, and `open-in-view` is false. No DB connection is held during the 60 s provider call. The file is written first, then one transaction stores both messages and the image row (`saveAndFlush`). The file is removed if that transaction fails. A concurrent duplicate send also removes the unused file.
- Conversation delete: the keys are read inside the transaction before the delete. File deletion runs in `afterCommit` and is best effort. A rollback deletes no files.
- All queries are JPQL with bound parameters and a `Pageable` limit. Reads are owner-scoped by `user_id`.
- Logs carry ids, sizes and durations only. No prompts, bytes or PII.

### Applied Rules
- [db] Migrations are forward-only and safe on live data (knowledge/database.md)
- [db] Index the keyset sort columns (knowledge/database.md)
- [db] No external I/O inside a DB transaction (knowledge/database.md)
- [security] Parameterized queries, owner-scoped access, no PII in logs (knowledge/security.md)
