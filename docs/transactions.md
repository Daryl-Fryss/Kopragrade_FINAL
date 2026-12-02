# Transactions and Concurrency

KopraGrade relies on PostgreSQL transactions for every operation that changes more than one row.
The API uses SQLAlchemy's `AsyncSession`; a request either commits as a whole or rolls back as a
whole.

## ACID in this project

| Property | How the app guarantees it |
|---|---|
| **Atomicity** | A grading writes `copra_samples`, `copra_images` and `classification_results` in one transaction. If any insert fails, `await db.rollback()` removes all three. The photo file is deleted too, so no orphan file remains. |
| **Consistency** | `CHECK` constraints keep roles, statuses, class names and confidence in valid ranges. Foreign keys prevent orphan rows. `UNIQUE (farmer_id, buyer_id)` prevents duplicate permissions. |
| **Isolation** | PostgreSQL's default `READ COMMITTED` is enough because each request works on its own rows and the unique constraint resolves simultaneous access requests. A database advisory lock keeps sample codes unique. |
| **Durability** | PostgreSQL writes committed data to its write-ahead log before acknowledging the commit. Backups are described in `docs/backup_recovery.md`. |

## Transaction 1 — one grading (all or nothing)

Code: `backend/app/routers/classification.py`

```python
sample = CopraSample(user_id=user.id, sample_code=..., date_collected=today)
db.add(sample)
await db.flush()                      # get sample_id

image_row = CopraImage(sample_id=sample.sample_id, image_path=..., data=...)
db.add(image_row)
await db.flush()                      # get image_id

result = ClassificationResult(
    image_id=image_row.image_id,
    quality_class_id=quality_class_id,
    confidence_score=confidence,
)
db.add(result)
await db.flush()
result_id = result.result_id
await db.commit()                     # one commit for all three rows
except Exception:
    await db.rollback()
    _remove_file(file_path)           # no photo without a database record
    raise
```

**Why it matters:** a grading is one logical record. Without the transaction, a crash after the
sample insert would leave a sample with no image and no result. The automated tests
`test_fake_image_is_rejected_and_nothing_saved`, `test_model_crash_is_500_and_nothing_saved`,
`test_not_copra_label_is_rejected_and_nothing_is_saved` and
`test_missing_required_detector_is_503_and_nothing_saved` prove that rejected or failed requests
leave the row counts unchanged.

### Manual rollback demonstration

Run this in `psql` or pgAdmin. Nothing is kept because the transaction ends with `ROLLBACK`.

```sql
BEGIN;

INSERT INTO kopragrade.users (username, password, name, email, role)
VALUES ('rollback_demo', 'not-a-real-hash', 'Rollback Demo', 'rollback@example.com', 'farmer');

SELECT count(*) AS inside_transaction
FROM kopragrade.users
WHERE email = 'rollback@example.com';       -- 1

ROLLBACK;

SELECT count(*) AS after_rollback
FROM kopragrade.users
WHERE email = 'rollback@example.com';       -- 0
```

The same pattern works for a failed foreign key: the whole statement group is undone, so the
database never keeps a partial grading.

## Transaction 2 — access requests and revocation

Code: `backend/app/routers/access.py`

- **Create or re-ask.** The API looks for the `(farmer_id, buyer_id)` row. If it exists with
  `rejected` or `revoked`, it updates the same row back to `pending`, sets a new `requested_at`
  and clears `responded_at`, then commits. If two "ask again" requests arrive at the same moment,
  the unique constraint lets only one row exist; the loser gets a `409` after a rollback.
- **Approve/reject.** The farmer's decision changes `status` and `responded_at` in one `UPDATE`
  and commits. The access check on every later read sees the new status immediately.
- **Revoke.** The farmer changes `status` to `revoked`. No rows are deleted, so the history of the
  relationship remains visible to the farmer while the buyer immediately loses access.

```sql
-- A farmer approves one pending request (only that farmer's row can change).
UPDATE kopragrade.access_requests
SET status = 'approved', responded_at = CURRENT_TIMESTAMP
WHERE request_id = 42
  AND farmer_id = 7
  AND status = 'pending';
-- rowcount 1 = approved; rowcount 0 = wrong farmer or already answered
```

The stored procedure `kopragrade.sp_approve_access(request_id, farmer_id)` in
`database/advanced.sql` performs exactly this guarded update and raises an exception when the
request is not pending for that farmer. The API uses the equivalent ORM update so it can return the
same JSON shape as the rest of the endpoints.

## Transaction 3 — password change and reset

Code: `backend/app/routers/auth.py`, `backend/app/routers/users.py`

A password change or reset performs one atomic update:

```sql
UPDATE kopragrade.users
SET password = $1,                 -- new bcrypt hash
    token_version = token_version + 1,
    reset_token_hash = NULL,
    reset_token_expires = NULL
WHERE user_id = $2;
```

`token_version` is included in every JWT. Incrementing it invalidates all older tokens, so after a
reset a stolen old token stops working. The reset code is stored only as a SHA-256 hash; the plain
code exists only in the email.

## Concurrency details

| Risk | Protection |
|---|---|
| Two uploads receive the same `sample_code` | PostgreSQL advisory lock (`SAMPLE_CODE_LOCK`) around code generation, plus the `UNIQUE` constraint on `sample_code`. |
| Two buyers send a request to the same farmer at the same time | `UNIQUE (farmer_id, buyer_id)`; the API catches `IntegrityError`, rolls back and returns `409`. |
| Two farmers answer the same request | The API reads the request with `FOR UPDATE`-style ownership checks and only updates a `pending` row; the second caller receives `409`. |
| A deleted user's token is replayed | `token_version` and a fresh user lookup on every request; `test_token_of_deleted_user_is_rejected` covers this. |
| A slow model call holds a transaction open | The model runs **before** the insert transaction starts. The transaction is short: three inserts and a commit. |
| A file upload succeeds but the DB insert fails | `rollback()` plus `_remove_file()` deletes the saved photo. |

## Isolation level

The app uses PostgreSQL's default **READ COMMITTED**. This is sufficient because:

- each transaction touches its own new rows;
- uniqueness is enforced by constraints, not by application-level "check then insert";
- reads that enforce privacy always re-check the current `access_requests.status` in the same
  query, so a revoked buyer cannot keep reading stale data.

A stricter `SERIALIZABLE` level is not needed for this workload and would add retry handling to
simple inserts.

## Verifying a transaction in pgAdmin

1. Open a Query Tool on `kopragrade_db`.
2. Run `BEGIN;` followed by an `INSERT`/`UPDATE`.
3. Open a second Query Tool and query the row: it is not visible to the second session until the
   first session commits.
4. Run `ROLLBACK;` in the first session and query again: the change is gone.

This demonstrates atomicity and isolation without changing the application data.
