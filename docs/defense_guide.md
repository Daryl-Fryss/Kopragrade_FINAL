# Defense Guide

A short, honest script for presenting KopraGrade. Each section gives the claim, the proof, and the
likely question.

## 1. One-sentence description

> KopraGrade lets a farmer photograph dried copra, checks that the photo really contains copra,
> grades it as **Well-Dried**, **Moderately Dried** or **Poorly Dried**, and keeps a private history
> that a buyer can see only after the farmer approves access.

## 2. Architecture (30 seconds)

```
Flutter (Android / iOS / web)
        |  HTTPS + JWT
        v
FastAPI  (one Python service)
   |-- auth + roles (farmer / buyer)
   |-- access-request privacy checks
   |-- copra detector (gate)  ->  quality model (ONNX MobileNetV2)
   |-- photos saved to PostgreSQL (bytea) and to disk
        |
        v
PostgreSQL  schema kopragrade
```

**Why this shape:** one deployable backend, no separate model microservice, and photos in the
database so a free host with an ephemeral disk does not lose them.

## 3. Six-table database

| Table | Purpose |
|---|---|
| `users` | Farmer/buyer accounts, bcrypt password, token version |
| `copra_samples` | One sample per grading (owned by a user) |
| `copra_images` | The photo, including a downscaled JPEG in `bytea` |
| `quality_classes` | Reference: exactly three official grades |
| `classification_results` | Grade + confidence + time for one image |
| `access_requests` | Pending/approved/rejected/revoked permission between a buyer and a farmer |

**Proof:** `database/schema.sql`, `docs/erd.png`, `docs/data_dictionary.md`, and the test
`test_database_has_exactly_the_six_tables_and_no_recommendations`.

**Likely question — "Why no `recommendations` table?"**
> The recommendation is generated from the grade by `grading_rules.py`. Storing it would duplicate
> derivable text and let old records drift from the current rules.

**Likely question — "Why no `buyer_permissions` table?"**
> `access_requests` already holds the whole permission lifecycle with a status column and a unique
> `(farmer_id, buyer_id)` pair. A second table would duplicate that state.

## 4. Normalization

- **1NF:** atomic columns, no repeating groups; each many-side is its own row.
- **2NF:** every base table has a single-column primary key, so partial dependencies are impossible.
- **3NF/BCNF:** grade name/description live only in `quality_classes`; results reference the grade
  by `quality_class_id`. Every determinant is a candidate key.

**Proof:** `docs/normalization.md`, with the dependency table and the BCNF check.

**Likely question — "Isn't storing JPEG bytes in `copra_images.data` a normalization problem?"**
> It is one atomic value per image, not a repeating group. It is a deliberate availability decision
> so a stateless host does not lose photos.

## 5. Transactions and concurrency

- A grading inserts sample + image + result in **one transaction**; a failure rolls all three back
  and deletes the saved file.
- Access requests use a **unique `(farmer_id, buyer_id)`** pair, so simultaneous requests cannot
  create duplicates.
- Sample codes are generated under a **PostgreSQL advisory lock** plus a unique constraint.
- Password reset and change increment `token_version`, which invalidates every older JWT.

**Proof:** `docs/transactions.md` and the rollback tests
(`test_fake_image_is_rejected_and_nothing_saved`,
`test_model_crash_is_500_and_nothing_saved`,
`test_sample_codes_are_unique_even_with_parallel_uploads`).

**Demo:** run the `BEGIN; INSERT; SELECT; ROLLBACK; SELECT;` example live.

## 6. Advanced SQL (IT 108)

| Object | Kind | What it proves |
|---|---|---|
| `v_grading_details` | view | Multi-table reporting without repeating SQL |
| `v_access_summary` | view | Aggregated permission counts |
| `fn_grade_counts(user_id)` | function | Computation inside PostgreSQL |
| `sp_approve_access(request_id, farmer_id)` | procedure | Guarded state change with an exception on misuse |
| `trg_protect_quality_classes` | trigger | Blocks changing/deleting reference grades |

**Proof:** `database/advanced.sql` and `test_advanced_database_objects_exist`.

**Live check:**
```sql
SELECT * FROM kopragrade.v_access_summary LIMIT 5;
SELECT * FROM kopragrade.fn_grade_counts(1);
-- trigger blocks this even for the owner:
UPDATE kopragrade.quality_classes SET description = 'x' WHERE class_name = 'Well-Dried';
-- ERROR: quality classes are reference data and cannot be changed
```

## 7. GRANT / REVOKE and least privilege

| Role | Rights |
|---|---|
| `kopragrade_app` | SELECT/INSERT/UPDATE/DELETE on app tables, sequence use; **no DDL, no TRUNCATE** |
| `kopragrade_readonly` | SELECT only |
| `postgres` | Owner: schema creation and migrations |

**Proof:** `database/roles.sql`, `docs/database_security.md`, and the recorded `SET ROLE` output:

```
app UPDATE: OK (rolled back)
readonly blocked: INSERT - InsufficientPrivilegeError
readonly blocked: UPDATE - InsufficientPrivilegeError
readonly blocked: DELETE - InsufficientPrivilegeError
app UPDATE quality_classes blocked by trigger: RaiseError
```

**Be honest:** the delivered `DATABASE_URL` still uses the owner account. The roles are created and
verified; switching the app to `kopragrade_app` is an owner decision because it changes the
deployed credential. Say that clearly.

## 8. Query optimization

- Indexes for each access path: history by user/time, image by sample, result by image/class, access
  by farmer/buyer/status, reset token.
- Real `EXPLAIN (ANALYZE, BUFFERS)` on 132-row results: **~1.1 ms**, nested loops with primary-key
  lookups, a sequential scan that is correct for a small table, and a `Memoize` for the three grades.

**Proof:** `docs/query_optimization.md`, `database/queries.sql`.

**Likely question — "Why is there a Seq Scan if you created indexes?"**
> The table has 132 rows in one buffer, so PostgreSQL correctly chooses a sequential scan. The plan
> changes to index scans as the data grows; the planner decides by cost.

## 9. Backup and recovery

- `pg_dump -Fc` backup, then `pg_restore` into a **throwaway** database.
- The restore run matched row counts exactly.
- RPO 24 h with daily backups, RTO under 30 min at this size.
- Incident runbook: stop writes, preserve evidence, restore to a new DB, verify, switch URL, document.

**Proof:** `docs/backup_recovery.md` with the real counts (138,388-byte dump).

## 10. Password reset and email delivery

**Implemented end to end in code:** request → one-time code → email → reset → all old sessions
invalidated. The code is stored only as a SHA-256 hash and expires.

**Delivery channel:** Brevo or Resend over **HTTPS (port 443)**, because Render's free plan blocks
outbound SMTP ports. SMTP and a log fallback exist for local development.

**Honest status:** no provider API key is present, so production delivery is the one remaining
owner input. The local Gmail password is not a valid 16-character app password. `/api/health`
reports exactly which provider is active and whether it is configured.

**Do not claim** that a real email was delivered in production until the key is added and verified.

## 11. Device notifications

- Local notifications via `flutter_local_notifications` on Android, iOS and web.
- Triggered by grading complete (upload and scan), account creation, and the Profile test button.
- No Firebase credentials were available, so this is **not** remote push to a closed app. Say so.

**Proof:** `docs/notifications.md`, `frontend/lib/core/device_notifications.dart`.

## 12. Security and privacy

- Farmer records private by default; buyer needs approval; farmer can revoke at any time.
- Every read re-checks the current `access_requests.status`; unauthorized photo access returns 404.
- bcrypt passwords, JWT with `token_version`, hashed reset codes.
- Generic login and forgot-password responses prevent account enumeration.
- SQLAlchemy parameter binding; no string-concatenated SQL.

## 13. Testing evidence

| Suite | Result |
|---|---|
| Backend pytest | **74 passed** |
| `flutter analyze` | **No issues** |
| `flutter test` | **27 passed** |
| Roles `SET ROLE` | app writes, readonly denied, trigger blocks |
| Backup restore | counts matched |
| Live health | verified after deploy |

Full detail: `docs/testing.md`.

## 14. Live demo order (about 8 minutes)

1. Show `/api/health` (model, detector, email status).
2. Register a farmer; show the welcome notification.
3. Upload a real copra photo → grade + confidence + recommendation.
4. Try a non-copra photo → rejected, nothing saved.
5. Show History and the filters.
6. Register/login a buyer → request access → farmer approves → buyer sees records → farmer revokes
   → buyer loses access.
7. Show the ERD and one `EXPLAIN` plan.
8. Show the role check output and the restore-test counts.
9. Reset-password flow (state the email-key limitation honestly).
10. Close with limitations and future work.

## 15. Limitations to state up front

- Remote push (FCM) is not implemented; local notifications are.
- Real password-reset email needs the owner's provider key and a verified sender.
- The app connects as the database owner; the least-privilege role is ready but not switched.
- The model's accuracy depends on its training data; confidence and "needs review" are shown.
- Row-level security is not enabled; privacy is enforced in the API.
- The forgot-password throttle is in-process, suitable for one worker.

Stating these before the panel asks is stronger than being caught.
