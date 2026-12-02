# Data Dictionary

Database: `kopragrade_db` (PostgreSQL 16/18)  
Schema: `kopragrade`  
Source of truth: `database/schema.sql`, `database/seed.sql`, `database/advanced.sql`

The database has **six base tables**. Views, functions and triggers are listed at the end and are
created by `database/advanced.sql`. The FastAPI app never stores the recommendation text; it is
derived from the grade at read time.

---

## 1. `users`

One row per farmer or buyer. This is the login and profile table.

| Column | Type | Null | Default | Constraints / meaning |
|---|---|---|---|---|
| `user_id` | `INTEGER` | no | identity | Primary key. |
| `username` | `VARCHAR(50)` | no | — | Unique login name. |
| `password` | `VARCHAR(255)` | no | — | **bcrypt hash** of the password; never the plain password. |
| `name` | `VARCHAR(100)` | no | — | Display name shown to the other side of an access request. |
| `email` | `VARCHAR(255)` | no | — | Unique; normalised to lower case and used to log in. |
| `role` | `VARCHAR(10)` | no | — | `farmer` or `buyer` (`chk_users_role`). |
| `contact` | `VARCHAR(50)` | yes | `NULL` | Optional phone number or contact text. |
| `token_version` | `INTEGER` | no | `0` | Incremented on password change/reset so old JWTs stop working. |
| `reset_token_hash` | `VARCHAR(64)` | yes | `NULL` | SHA-256 hex digest of the current one-time reset code. The code itself is never stored. |
| `reset_token_expires` | `TIMESTAMP` | yes | `NULL` | Expiry of the reset code, stored in UTC. |

Indexes: primary key on `user_id`, unique indexes on `username` and `email`,
`ix_users_reset_token_hash` on `reset_token_hash`.

---

## 2. `copra_samples`

One row per sample that a user submits (or per private buyer scan).

| Column | Type | Null | Default | Constraints / meaning |
|---|---|---|---|---|
| `sample_id` | `INTEGER` | no | identity | Primary key. |
| `user_id` | `INTEGER` | no | — | FK → `users.user_id`. Owner of the sample (farmer or buyer). |
| `sample_code` | `VARCHAR(30)` | no | — | Unique, human-readable code such as `COPRA-2026-001`. |
| `date_collected` | `DATE` | no | `CURRENT_DATE` | Calendar date of the sample. |

Indexes: `idx_samples_user(user_id)`.

The API creates the sample code inside a transaction with an advisory lock, so two simultaneous
uploads cannot receive the same code.

---

## 3. `copra_images`

The photo that belongs to a sample. Only the API serves it, and only to the owner or an approved
buyer.

| Column | Type | Null | Default | Constraints / meaning |
|---|---|---|---|---|
| `image_id` | `INTEGER` | no | identity | Primary key. |
| `sample_id` | `INTEGER` | no | — | FK → `copra_samples.sample_id`. |
| `image_path` | `VARCHAR(255)` | no | — | Relative path such as `uploaded_images/3f2a....jpg`. |
| `data` | `BYTEA` | yes | `NULL` | Downscaled JPEG bytes, so a photo survives a stateless host and a filesystem reset. |

Indexes: `idx_images_sample(sample_id)`. `image_path` is not declared unique because the app
generates a random file name; the column is an attribute of the image, not its identity.

---

## 4. `quality_classes`

Reference data: exactly the three official drying grades. The app only reads this table.

| Column | Type | Null | Default | Constraints / meaning |
|---|---|---|---|---|
| `quality_class_id` | `INTEGER` | no | identity | Primary key. |
| `class_name` | `VARCHAR(50)` | no | — | Unique; must be `Well-Dried`, `Moderately Dried` or `Poorly Dried` (`chk_class_name`). |
| `description` | `TEXT` | yes | `NULL` | Plain-language description shown in the app. |

Seed rows: `database/seed.sql` inserts the three grades with `ON CONFLICT DO NOTHING`.
The trigger `trg_protect_quality_classes` blocks `UPDATE` and `DELETE` on this table so a typo
cannot silently change a grade name.

---

## 5. `classification_results`

The model's output for one image.

| Column | Type | Null | Default | Constraints / meaning |
|---|---|---|---|---|
| `result_id` | `INTEGER` | no | identity | Primary key. |
| `image_id` | `INTEGER` | no | — | FK → `copra_images.image_id`. |
| `quality_class_id` | `INTEGER` | no | — | FK → `quality_classes.quality_class_id`. |
| `confidence_score` | `NUMERIC(5,2)` | no | — | 0–100 (`chk_confidence_range`). Two decimal places. |
| `classified_at` | `TIMESTAMP` | no | `CURRENT_TIMESTAMP` | Saved in UTC by the API; the app converts it to the user's time zone. |

Indexes: `idx_results_image(image_id)`, `idx_results_class(quality_class_id)`,
`idx_results_time(classified_at DESC)`.

A confidence below `LOW_CONFIDENCE_THRESHOLD` (default 70) is flagged **needs review** by the API;
it is still stored because it is a real result. A confidence below `REJECT_BELOW_CONFIDENCE`
(default 50) is rejected before any row is written.

---

## 6. `access_requests`

The permission lifecycle between one buyer and one farmer.

| Column | Type | Null | Default | Constraints / meaning |
|---|---|---|---|---|
| `request_id` | `INTEGER` | no | identity | Primary key. |
| `farmer_id` | `INTEGER` | no | — | FK → `users.user_id`, `ON DELETE CASCADE`. Owner of the records. |
| `buyer_id` | `INTEGER` | no | — | FK → `users.user_id`, `ON DELETE CASCADE`. Requester. |
| `status` | `VARCHAR(10)` | no | `'pending'` | `pending`, `approved`, `rejected` or `revoked` (`chk_access_status`). |
| `message` | `VARCHAR(255)` | yes | `NULL` | Optional note from the buyer. |
| `requested_at` | `TIMESTAMP` | no | `CURRENT_TIMESTAMP` | When the buyer asked. |
| `responded_at` | `TIMESTAMP` | yes | `NULL` | When the farmer approved/rejected/revoked. |

Constraints and indexes:

- `uq_access_farmer_buyer UNIQUE (farmer_id, buyer_id)` — one relationship row per pair.
- `chk_access_not_self CHECK (farmer_id <> buyer_id)` — no self-requests.
- `idx_access_farmer(farmer_id, status)` and `idx_access_buyer(buyer_id, status)`.

**Only `status = 'approved'` grants a buyer access.** Revoking changes the same row to `revoked`,
so access disappears immediately without deleting history.

---

## Advanced objects (`database/advanced.sql`)

| Object | Kind | Purpose |
|---|---|---|
| `v_grading_details` | view | Joins results, images, samples, users and grades into one readable row. Used by reports and the backup demonstration. |
| `v_access_summary` | view | Pending/approved counters per farmer for dashboards. |
| `fn_grade_counts(p_user_id)` | function | Returns grade totals for one user, calculated inside PostgreSQL. |
| `sp_approve_access(p_request_id, p_farmer_id)` | procedure | Approves a pending request only when it belongs to that farmer; raises an exception otherwise. |
| `trg_protect_quality_classes` | trigger | Rejects `UPDATE`/`DELETE` on the reference grades. |

`db_setup.py` runs `schema.sql`, `seed.sql` and then `advanced.sql`, so a new installation gets the
same objects automatically.

## Derived values (not stored)

| Value | Where it comes from |
|---|---|
| Recommendation text | `backend/app/services/grading_rules.py`, based on the grade |
| `needs_review` | `confidence_score < LOW_CONFIDENCE_THRESHOLD` |
| `grade_description` | `quality_classes.description` |
| `farmer_name`, `owner_role` | Join to `users` through `copra_samples` |
| Image URL | `/api/images/{filename}` built from `copra_images.image_path` |
