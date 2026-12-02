# Database Normalization

The schema is in **Third Normal Form (3NF)** and, in practice, **Boyce–Codd Normal Form (BCNF)**
for every table. The analysis below uses the real columns in `database/schema.sql`.

## Notation

`X → Y` means "X determines Y". A **candidate key** is a minimal set of columns that uniquely
identifies a row. `user_id`, `sample_id`, `image_id`, `result_id`, `request_id` and
`quality_class_id` are surrogate primary keys; `email`, `username`, `sample_code` and
`class_name` are additional unique keys.

---

## First Normal Form (1NF) — atomic values, no repeating groups

| Requirement | Evidence |
|---|---|
| Every column holds one value | `name`, `email`, `contact`, `status`, `confidence_score`, `classified_at` are single scalar columns. There is no comma-separated list or array. |
| No repeating group | A farmer's many samples are separate `copra_samples` rows. A sample's photos are separate `copra_images` rows. A buyer's many access requests are separate `access_requests` rows. Grades are separate `classification_results` rows. |
| Each row is identifiable | Every table has a primary key (`user_id`, `sample_id`, `image_id`, `quality_class_id`, `result_id`, `request_id`). |
| Consistent domain per column | `role` is limited to two values, `status` to four, `class_name` to three, and `confidence_score` to 0–100 by `CHECK` constraints. |

`copra_images.data` stores one JPEG per row. It is a single binary value, not a repeating group;
it is a deliberate availability decision explained below.

## Second Normal Form (2NF) — no partial dependency on part of a key

All base tables use a **single-column** primary key, so a partial dependency is impossible:
there is no composite primary key whose subset could determine a non-key column.

`access_requests` also has a unique composite key `(farmer_id, buyer_id)`, but the primary key is
`request_id`. The descriptive columns (`status`, `message`, `requested_at`, `responded_at`) depend
on the **request**, not on only the farmer or only the buyer. The same is true for
`classification_results`: `confidence_score` and `classified_at` depend on the result (identified by
`result_id`), not on the image or the grade alone.

## Third Normal Form (3NF) — no transitive dependency

A non-key column must depend on the key, the whole key, and nothing but the key.

| Table | Functional dependencies | Why it is 3NF |
|---|---|---|
| `users` | `user_id → username, password, name, email, role, contact, token_version, reset_token_hash, reset_token_expires` | Every non-key attribute describes the user. `username` and `email` are candidate keys; `name`, `role` and `contact` do not determine each other. |
| `copra_samples` | `sample_id → user_id, sample_code, date_collected` | `sample_code` is an alternate key. The owner and collection date describe the sample, not another non-key column. |
| `copra_images` | `image_id → sample_id, image_path, data` | All three describe the image. `image_path` is not used as a key. |
| `quality_classes` | `quality_class_id → class_name, description`; `class_name → quality_class_id, description` | Both are candidate keys. The description describes the grade, not the ID. |
| `classification_results` | `result_id → image_id, quality_class_id, confidence_score, classified_at` | The foreign keys point at the image and the grade; the confidence and time describe this result. The grade **name/description** is not copied here, so there is no transitive dependency `result_id → quality_class_id → class_name`. |
| `access_requests` | `request_id → farmer_id, buyer_id, status, message, requested_at, responded_at`; `(farmer_id, buyer_id) → request_id, status, message, requested_at, responded_at` | The status and response time describe the request relationship, not the farmer or buyer separately. |

The important 3NF decision is the separation of **grades** from **results**:

```
classification_results.quality_class_id → quality_classes.quality_class_id
quality_classes.class_name             → description
```

If `class_name` and `description` were copied into every result row, changing a description would
require updating many rows and could leave inconsistent copies. Keeping the reference table means
one update changes the grade description everywhere without touching historical results.

## BCNF check

Every determinant in the dependencies above is a candidate key:

- `user_id`, `username`, `email` are candidate keys of `users`.
- `sample_id`, `sample_code` are candidate keys of `copra_samples`.
- `image_id` is the only candidate key of `copra_images`.
- `quality_class_id`, `class_name` are candidate keys of `quality_classes`.
- `result_id` is the only candidate key of `classification_results`.
- `request_id`, `(farmer_id, buyer_id)` are candidate keys of `access_requests`.

Therefore there is no dependency whose left side is not a superkey. The schema is in BCNF.

---

## Anomalies the design prevents

| Anomaly | Without normalization | With this schema |
|---|---|---|
| **Insert** | Could not record a new grade until a result used it. | `quality_classes` stores the three grades independently. |
| **Update** | Changing a grade description would touch every result row. | One row in `quality_classes`. |
| **Delete** | Deleting the last result for a grade could erase the grade itself. | The grade row is separate and protected by a trigger. |
| **Duplicate access** | A buyer/farmer pair could have several contradictory permissions. | `UNIQUE (farmer_id, buyer_id)` and one `status` column. |
| **Orphan data** | A sample could point at a missing user or image. | Foreign keys on every child table. |

## Deliberate design decisions that are **not** normalization violations

1. **`copra_images.data` stores the JPEG bytes.** It is one atomic value per image. The project
   keeps the file path as well, but the bytes let a photo survive a stateless host (the deployed
   API may not keep its local filesystem between restarts).
2. **The recommendation is not stored.** It is generated from the grade by
   `grading_rules.py`. Storing it would duplicate derivable text and make old records drift from
   the current rules.
3. **`users.name` and `users.email` are both in `users`.** They are attributes of the user. The
   email is the login identifier and is deliberately not moved into a separate "contacts" table,
   because every user has exactly one login email.
4. **Buyer scans use `copra_samples` with the buyer as `user_id`.** Ownership is a property of the
   sample, so the same table serves farmers and buyers without a nullable "farmer_id/buyer_id"
   pair. The role is read from `users.role`; the privacy rule is enforced by the API.
5. **`access_requests` is reused instead of inserting a new row for every request.** The unique
   pair plus a status column records the current relationship and keeps a single history point
   (`requested_at`, `responded_at`). This avoids duplicate permission rows for the same pair.

## Verification query

The following query lists every non-key column and the key it depends on; it is a quick review aid,
not an automatic normal-form prover:

```sql
SELECT table_name, column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'kopragrade'
ORDER BY table_name, ordinal_position;
```

The automated test `test_database_has_exactly_the_six_tables_and_no_recommendations` confirms the
final six-table shape, and `test_advanced_database_objects_exist` confirms the views, function,
procedure and trigger are present after `python -m app.db_setup`.
