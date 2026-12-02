# Database and System Maintenance

This is the routine that keeps the KopraGrade database healthy between demos and after deployment.
It is written for the actual stack: PostgreSQL 16/18, FastAPI on Render, Flutter web/Android.

## 1. Daily / weekly checklist

| When | Task | Command or place |
|---|---|---|
| Daily (production) | Check the API health | `GET https://kopragrade-api.onrender.com/api/health` — `status`, `model_loaded`, `copra_detector_loaded`, `password_reset_email.configured` |
| Daily | Check new errors | Render logs; also `logs/errors.log` locally |
| Weekly | Confirm a backup exists and is not zero bytes | `backups/` or the provider's backup list |
| Weekly | Review disk/database size | SQL below |
| Weekly | Review `idx_scan` for unused indexes | SQL below |
| Monthly | `VACUUM (ANALYZE)` during a quiet period | pgAdmin maintenance tool or SQL below |
| Monthly | Test a restore into a throwaway database | `docs/backup_recovery.md` |
| Monthly | Update dependencies and run tests | `pip install -r requirements-dev.txt`, `pytest`; `flutter pub outdated`, `flutter test` |
| Before each demo | Run the full test suites and one end-to-end grading | `pytest`, `flutter test`, manual upload |
| After a schema change | Re-run `python -m app.db_setup` and `database/roles.sql` | Idempotent |

## 2. Health checks

The API exposes the same answer at `/api/health`, `/health` and `/healthz`:

```json
{
  "status": "ok",
  "model_loaded": true,
  "copra_detector_loaded": true,
  "password_reset_email": { "provider": "brevo", "configured": true }
}
```

What to do when a field is wrong:

| Field | Problem | Action |
|---|---|---|
| `status` not `ok` | Database or app failure | Check Render logs and the database connection. |
| `model_loaded = false` | Model file missing/corrupt | Restore `backend/model/kopragrade.onnx` and `class_names.json`; restart. |
| `copra_detector_loaded = false` | Detector missing | Restore `copra_detector.json`; grading returns 503 until then. |
| `password_reset_email.configured = false` | No email channel | Add `BREVO_API_KEY`/`RESEND_API_KEY` and `EMAIL_FROM` (see `docs/email_delivery.md`). |

`model_error` and `detector_error` in the same response explain a failed load. They never expose a
secret.

## 3. Database size and growth

```sql
SELECT pg_size_pretty(pg_database_size(current_database())) AS database_size;

SELECT relname,
       pg_size_pretty(pg_total_relation_size(relid)) AS total_size,
       n_live_tup, n_dead_tup, last_autovacuum, last_autoanalyze
FROM pg_stat_user_tables
WHERE schemaname = 'kopragrade'
ORDER BY pg_total_relation_size(relid) DESC;
```

At the time of writing the demo database is about **8.9 MB**, with roughly 130 gradings and 155
accounts. Growth is dominated by `copra_images.data` (each downscaled JPEG is tens of kilobytes).
A thousand gradings add only tens of megabytes.

If the database grows unexpectedly, check for repeated uploads or a retry loop. The API rejects a
photo before saving when it is not copra, so a failed detection does not add rows.

## 4. Vacuum and analyze

Autovacuum is enabled by default. For a manual maintenance window:

```sql
VACUUM (ANALYZE) kopragrade.users;
VACUUM (ANALYZE) kopragrade.copra_samples;
VACUUM (ANALYZE) kopragrade.copra_images;
VACUUM (ANALYZE) kopragrade.classification_results;
VACUUM (ANALYZE) kopragrade.access_requests;
```

`VACUUM` reclaims space from dead tuples; `ANALYZE` refreshes planner statistics. Do not run
`VACUUM FULL` on a live database unless necessary: it locks the table and rewrites it.

## 5. Index health

```sql
SELECT relname AS table_name, indexrelname AS index_name, idx_scan, idx_tup_read
FROM pg_stat_user_indexes
WHERE schemaname = 'kopragrade'
ORDER BY idx_scan ASC, relname;
```

- `idx_scan = 0` after real use may mean the index is unused. Do not drop it during a demo; review
  it after enough traffic.
- Duplicate indexes (same columns, different names) should be consolidated.
- Missing-index symptoms: a history query becomes slow as rows grow. Run `EXPLAIN (ANALYZE,
  BUFFERS)` and compare with `docs/query_optimization.md`.

## 6. Connection and transaction health

```sql
SELECT state, count(*)
FROM pg_stat_activity
WHERE datname = current_database()
GROUP BY state;

SELECT pid, now() - xact_start AS age, state, query
FROM pg_stat_activity
WHERE xact_start IS NOT NULL
ORDER BY age DESC
LIMIT 10;
```

A long-running `idle in transaction` session can hold locks. The API uses short transactions and
always closes the session; if one appears, investigate the deploy that introduced it. Never kill a
session during a demo without checking what it is doing.

## 7. Logs

| Log | Location | What to look for |
|---|---|---|
| API request errors | `logs/errors.log` (local) or Render logs | 500s, database timeouts, model/detector failures |
| Password-reset delivery | API log (provider name only, never the code unless the log fallback is on) | `Password reset email sent ... via brevo` |
| Render deploy log | Render dashboard | startup errors, missing environment variables |
| PostgreSQL log | Local PostgreSQL data directory / provider | connection failures, constraint violations |

Do not log passwords, JWT tokens or reset codes in production. `LOG_RESET_CODES` must be `false`
on Render (it is set to `"false"` in `render.yaml`).

## 8. Photo storage

The app stores a downscaled JPEG in `copra_images.data` and also a file in `uploaded_images/`.
The database copy is the durable one; the file is an optimization for the local demo.

- Do not delete files that are still referenced by `copra_images.image_path`.
- If disk space is low, the safe cleanup is to remove unreferenced files only:
  ```sql
  SELECT image_path FROM kopragrade.copra_images;
  ```
  Compare that list with the folder before deleting anything.
- Deleting a `copra_images` row also requires deleting its result (foreign key), so use the API or
  a transaction; never delete the image row alone.

## 9. Dependency and security updates

Backend:

```powershell
cd backend
.venv\Scripts\activate
pip install -r requirements-dev.txt
pytest
```

Frontend:

```powershell
cd frontend
flutter pub outdated
flutter pub upgrade --major-versions   # review the diff first
flutter analyze
flutter test
```

Update one major dependency at a time, run the tests, and rebuild the APK. TensorFlow and the
Flutter plugin ecosystem change quickly; pin versions in `requirements.txt` and `pubspec.lock`.

## 10. Render deployment notes

- The free web service sleeps after inactivity, so the first request after a nap is slow. Open
  `/api/health` a minute before a demo to wake it.
- Render's free plan blocks outbound SMTP ports (25/465/587). Password reset therefore uses an
  HTTPS email API on port 443.
- Set `LOG_RESET_CODES=false` in production.
- Set `CORS_ORIGINS` to the real web origin instead of `*` when the frontend is hosted.
- Secrets belong in Render's environment variables, never in `render.yaml` values that are
  committed. `sync: false` keeps a value out of the blueprint.
- After a deploy, verify `/api/health`, login, one grading and the password-reset email status.

## 11. Incident runbook

1. **Wake / check the service:** open `/api/health`. If it is down, check the Render dashboard and
   deploy logs.
2. **Database connection failure:** confirm `DATABASE_URL`, the database is running, and the
   password has not changed. Test with `psql`.
3. **Grading returns 503:** check `model_loaded` and `copra_detector_loaded`; restore the model
   files and restart. Until then, grading is intentionally unavailable rather than guessing.
4. **Password reset does not arrive:** check `password_reset_email.provider` and `configured`.
   If `configured` is false, add the API key/sender. If true, check the provider dashboard for
   bounces and the API log for an HTTP error. Never print the code in production logs.
5. **Suspected data loss:** stop writes, take a dump of the current state, restore the latest
   backup into a new database, verify counts, then switch `DATABASE_URL` (see
   `docs/backup_recovery.md`).
6. **Suspected unauthorized access:** revoke the buyer from the farmer's Access screen, rotate
   `JWT_SECRET` (this logs everyone out), and review `logs/errors.log` / Render logs. Change the
   affected password.
7. **After the incident:** write down the time, cause, data affected, recovery action and a
   follow-up task. Add a regression test if the cause was code.

## 12. Routine summary

A healthy deployment looks like this:

- `/api/health` returns `"status": "ok"` and both model flags are `true`;
- a new grading appears in History within a second;
- a buyer without approval sees no farmer records;
- a revoked buyer loses access immediately;
- the daily backup exists and a monthly restore test matches row counts;
- `logs/errors.log` has no new 500s;
- `flutter analyze` and both test suites pass.
