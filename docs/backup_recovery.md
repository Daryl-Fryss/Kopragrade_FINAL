# Backup and Recovery

A backup is only useful if it has been restored at least once. This document records the commands,
the real restore test that was run, and the routine for keeping backups current.

> The dump file contains real user data (including password hashes). It must **not** be committed
> to Git. The local `backups/` folder is excluded by this document's instructions; keep dumps in a
> private, access-controlled location.

## 1. What is backed up

| Object | Included by `pg_dump`? |
|---|---|
| Schema `kopragrade` and its six tables | Yes |
| Data rows (`users`, samples, images, results, access requests) | Yes |
| `copra_images.data` (downscaled JPEG bytes) | Yes |
| Views, function, procedure, trigger | Yes |
| Indexes and constraints | Yes |
| PostgreSQL roles and passwords | No — roles are recreated by `database/roles.sql`; passwords are set separately |
| Files in `uploaded_images/` | Yes indirectly: the downscaled JPEG is in `copra_images.data`. The original full-size file is not critical to the app. |

`pg_dump` uses a consistent snapshot, so a backup taken while the API is running is still
transactionally consistent.

## 2. Create a backup

Use the `pg_dump` that matches the server version. On the development machine it is:

```
C:\Program Files\PostgreSQL\18\bin\pg_dump.exe
```

Custom format (compressed, supports selective restore):

```powershell
$env:PGPASSWORD = "YOUR_POSTGRES_PASSWORD"
& "C:\Program Files\PostgreSQL\18\bin\pg_dump.exe" `
  -h localhost -p 5432 -U postgres -d kopragrade_db `
  -Fc -f "backups\kopragrade_$(Get-Date -Format yyyyMMdd_HHmm).dump"
```

Plain SQL (human-readable, good for a small database or a code review):

```powershell
& "C:\Program Files\PostgreSQL\18\bin\pg_dump.exe" `
  -h localhost -p 5432 -U postgres -d kopragrade_db `
  -Fp -f "backups\kopragrade.sql"
```

Do not put the password directly in a command that will be saved in shell history. Use
`PGPASSWORD`, a `.pgpass` file, or the interactive prompt.

## 3. Restore into a test database

Never test a restore by overwriting the live database.

```powershell
$env:PGPASSWORD = "YOUR_POSTGRES_PASSWORD"
$pg = "C:\Program Files\PostgreSQL\18\bin"

& "$pg\psql.exe" -h localhost -U postgres -d postgres -c "DROP DATABASE IF EXISTS kopragrade_restore_test;"
& "$pg\psql.exe" -h localhost -U postgres -d postgres -c "CREATE DATABASE kopragrade_restore_test;"
& "$pg\pg_restore.exe" -h localhost -U postgres -d kopragrade_restore_test `
  --no-owner --no-privileges "backups\kopragrade_YYYYMMDD_HHMM.dump"
```

Compare row counts:

```sql
SELECT 'users' AS table_name, count(*) FROM kopragrade.users
UNION ALL SELECT 'copra_samples', count(*) FROM kopragrade.copra_samples
UNION ALL SELECT 'copra_images', count(*) FROM kopragrade.copra_images
UNION ALL SELECT 'classification_results', count(*) FROM kopragrade.classification_results
UNION ALL SELECT 'access_requests', count(*) FROM kopragrade.access_requests
ORDER BY table_name;
```

Drop the test database when finished:

```powershell
& "$pg\psql.exe" -h localhost -U postgres -d postgres -c "DROP DATABASE kopragrade_restore_test;"
```

## 4. Actual restore test performed

The following was executed on the development machine on 2026-12-02:

| Step | Result |
|---|---|
| `pg_dump -Fc` of `kopragrade_db` | `backups/kopragrade_backup.dump`, **138,388 bytes** |
| `CREATE DATABASE kopragrade_restore_test` | Success |
| `pg_restore --no-owner --no-privileges` | Success, no errors |
| Row counts in the restored database | `access=17, images=132, results=132, samples=132, users=166` |
| Counts in the source database at that moment | Same five counts |
| Cleanup | Test database dropped |

The restored counts matched the source. (The source was later cleaned of rows created by an
accidental test run; the backup/restore procedure itself is unchanged and was verified before that
cleanup.)

## 5. Recovery procedure for a real incident

1. **Stop writes.** Put the API in maintenance mode (stop the Render service or point
   `DATABASE_URL` at a read-only role). This prevents new data from being written to a database
   you are about to replace.
2. **Preserve evidence.** Take a fresh dump of the damaged database before changing it:
   `pg_dump -Fc ... -f backups/incident_YYYYMMDD.dump`.
3. **Restore into a new database** (`kopragrade_restore`) using the steps above.
4. **Verify** row counts, the six base tables, the two views, the function, the procedure and the
   trigger:
   ```sql
   SELECT table_name FROM information_schema.tables
   WHERE table_schema = 'kopragrade' AND table_type = 'BASE TABLE';
   SELECT table_name FROM information_schema.views WHERE table_schema = 'kopragrade';
   SELECT routine_name FROM information_schema.routines WHERE routine_schema = 'kopragrade';
   ```
5. **Switch the app** by changing `DATABASE_URL` to the restored database, restart the API, and
   check `/api/health`, login, history and one grading.
6. **Re-apply roles** with `database/roles.sql` if the restore was done with `--no-owner` or on a
   new server.
7. **Document** the incident time, backup used, data loss window and follow-up action.

## 6. Backup schedule and retention

| Environment | Frequency | Retention | Where |
|---|---|---|---|
| Development / capstone demo | Before each major demo and after schema changes | Last 5 dumps | Local `backups/` (not in Git) |
| Render production (recommended) | Daily automated backup (PostgreSQL add-on or scheduled job) | 7–30 days | Provider-managed storage |
| Before a migration | Always | Until the migration is verified | Local + provider snapshot |

**RPO (recovery point objective):** at most 24 hours of data with a daily backup.  
**RTO (recovery time objective):** under 30 minutes for this database size (under 10 MB).

For Render, use the database dashboard's backup/restore feature or a scheduled `pg_dump` job. A
free instance may not include automated backups; in that case run a daily dump from a trusted
machine and store it outside the repository.

## 7. Restore checklist

- [ ] Dump file exists and is not zero bytes.
- [ ] `pg_restore --list` shows the `kopragrade` schema objects.
- [ ] Restore completes without errors.
- [ ] Row counts match the source.
- [ ] Six base tables, two views, function, procedure and trigger exist.
- [ ] `python -m app.db_setup` runs cleanly (it is idempotent).
- [ ] The API starts and `/api/health` reports `"status": "ok"`.
- [ ] A test login and one grading work.
- [ ] Roles are re-applied and privileges are verified (`database/roles.sql`).
- [ ] The test database is dropped so it cannot be confused with production.

## 8. What is not covered

- **Point-in-time recovery (PITR)** requires continuous WAL archiving. The free/local setup uses
  daily dumps instead. For a production deployment with a strict RPO, enable the provider's PITR.
- **Uploaded original photos outside the database** are not backed up by `pg_dump`. The database
  keeps a downscaled copy, which is what the app serves, so grading history remains usable.
- **Secrets** (`JWT_SECRET`, database password, email API key) are not in the dump. Store them in
  the hosting provider's secret manager and keep an offline copy.
