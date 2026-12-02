# Database Security: Roles, GRANT and REVOKE

The database uses **least privilege**: the application does not need to create tables, drop them,
or read every row as a superuser. `database/roles.sql` creates two roles and grants only what each
one needs.

> **Current status:** the delivered app still connects with the existing `postgres` account. The
> roles and privileges below are created and verified, but switching `DATABASE_URL` to
> `kopragrade_app` is an optional hardening step that must be done with the database owner's
> approval. The app's behavior does not depend on the role name.

## 1. Roles

| Role | Login? | Purpose | Privileges |
|---|---|---|---|
| `kopragrade_app` | Yes (no password in source) | The FastAPI application | `SELECT`, `INSERT`, `UPDATE`, `DELETE` on application tables; `USAGE, SELECT` on sequences. No DDL. |
| `kopragrade_readonly` | No | Reporting, dashboards, QA | `SELECT` only, including views. No writes, no sequence use. |
| `postgres` | Yes | Owner / migrations | Owns the schema and tables; runs `schema.sql`, `seed.sql`, `advanced.sql`, `roles.sql`. |

Neither application role is a superuser, cannot create databases or roles, cannot replicate, and
cannot bypass row-level security:

```sql
ALTER ROLE kopragrade_app      NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
ALTER ROLE kopragrade_readonly NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
```

## 2. GRANT / REVOKE statements

The full file is `database/roles.sql`. The important statements:

```sql
-- Database: PUBLIC gets nothing; the two roles get CONNECT.
REVOKE ALL ON DATABASE kopragrade_db FROM PUBLIC;
GRANT CONNECT ON DATABASE kopragrade_db TO kopragrade_app, kopragrade_readonly;

-- Schema: PUBLIC cannot create objects; the roles can use it.
REVOKE ALL ON SCHEMA kopragrade FROM PUBLIC;
GRANT USAGE ON SCHEMA kopragrade TO kopragrade_app, kopragrade_readonly;

-- Application: normal CRUD, but not TRUNCATE / REFERENCES / TRIGGER.
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA kopragrade TO kopragrade_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA kopragrade TO kopragrade_app;
REVOKE TRUNCATE, REFERENCES, TRIGGER ON ALL TABLES IN SCHEMA kopragrade FROM kopragrade_app;

-- Reporting: SELECT only.
GRANT SELECT ON ALL TABLES IN SCHEMA kopragrade TO kopragrade_readonly;
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
    ON ALL TABLES IN SCHEMA kopragrade FROM kopragrade_readonly;
REVOKE USAGE, UPDATE ON ALL SEQUENCES IN SCHEMA kopragrade FROM kopragrade_readonly;
```

Default privileges are set for future tables and sequences created by the owner:

```sql
ALTER DEFAULT PRIVILEGES IN SCHEMA kopragrade
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO kopragrade_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA kopragrade
    GRANT USAGE, SELECT ON SEQUENCES TO kopragrade_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA kopragrade
    GRANT SELECT ON TABLES TO kopragrade_readonly;
```

### Privilege matrix

| Object | `kopragrade_app` | `kopragrade_readonly` | `postgres` (owner) |
|---|---|---|---|
| `users` | SELECT, INSERT, UPDATE, DELETE | SELECT | ALL |
| `copra_samples` | SELECT, INSERT, UPDATE, DELETE | SELECT | ALL |
| `copra_images` | SELECT, INSERT, UPDATE, DELETE | SELECT | ALL |
| `quality_classes` | SELECT, INSERT, UPDATE, DELETE* | SELECT | ALL |
| `classification_results` | SELECT, INSERT, UPDATE, DELETE | SELECT | ALL |
| `access_requests` | SELECT, INSERT, UPDATE, DELETE | SELECT | ALL |
| `v_grading_details`, `v_access_summary` | SELECT | SELECT | ALL |
| Sequences | USAGE, SELECT | none | ALL |
| Schema DDL | **no** | **no** | yes |
| `TRUNCATE` | **no** | **no** | yes |

\* The trigger `trg_protect_quality_classes` blocks `UPDATE` and `DELETE` on `quality_classes`
even for the owner, so reference grades cannot be changed by accident. The app only reads them.

## 3. Verification performed

The roles were applied to the local database and tested with `SET ROLE` inside short transactions.
Actual output:

```text
app UPDATE: OK (rolled back)
readonly blocked: INSERT - InsufficientPrivilegeError
readonly blocked: UPDATE - InsufficientPrivilegeError
readonly blocked: DELETE - InsufficientPrivilegeError
app UPDATE quality_classes blocked by trigger: RaiseError
```

The positive checks were:

- `kopragrade_app` can `SELECT` from `users` (166 rows at the time) and `v_grading_details`
  (132 rows).
- `kopragrade_app` can `UPDATE` a user row; the test was rolled back, so no data changed.
- `kopragrade_readonly` can `SELECT`, but `INSERT`, `UPDATE` and `DELETE` all fail with
  `InsufficientPrivilegeError`.

The test that produced this output is repeatable with `psql`:

```sql
SET ROLE kopragrade_readonly;
SELECT count(*) FROM kopragrade.users;       -- allowed
INSERT INTO kopragrade.users (username, password, name, email, role)
VALUES ('x', 'x', 'x', 'x@example.com', 'farmer');  -- ERROR: permission denied
RESET ROLE;
```

## 4. Optional: switch the app to the least-privilege role

Do this only after a backup and with the owner's approval.

1. Give the application role a strong password, outside source control:
   ```sql
   ALTER ROLE kopragrade_app PASSWORD 'a-long-random-password';
   ```
2. Test the connection:
   ```powershell
   psql "postgresql://kopragrade_app:a-long-random-password@localhost:5432/kopragrade_db"
   ```
   ```sql
   SELECT count(*) FROM kopragrade.users;
   INSERT INTO kopragrade.access_requests (farmer_id, buyer_id, status)
   VALUES (1, 2, 'pending');  -- should work
   ROLLBACK;
   ```
3. Update the backend `.env` (and the Render environment variable):
   ```
   DATABASE_URL=postgresql+asyncpg://kopragrade_app:a-long-random-password@HOST:5432/kopragrade_db
   ```
4. Restart the API and check:
   - `/api/health` returns `"status": "ok"`;
   - login works;
   - one grading saves;
   - history and access approval work.
5. **Rollback:** put the original `postgres` URL back and restart. The schema is unchanged.

What the app cannot do as `kopragrade_app` (by design):

- `CREATE TABLE`, `ALTER TABLE`, `DROP TABLE`;
- `TRUNCATE`;
- create roles or databases;
- read `pg_authid` / other system catalogs that need superuser.

`python -m app.db_setup` must keep using the owner account, because it creates the schema. Do not
point the setup script at the application role.

## 5. Password and token security

| Item | Protection |
|---|---|
| User password | bcrypt hash in `users.password`; the plain password is never stored or logged. |
| JWT | signed with `JWT_SECRET`; contains `sub`, `role`, `ver` and expiry. |
| Password change/reset | increments `users.token_version`, so every old JWT becomes invalid. |
| Reset code | random, single-use, expires after `PASSWORD_RESET_MINUTES` (default 30). Only a SHA-256 hash is stored in `reset_token_hash`; the code exists only in the email. |
| Reset lookup | indexed by `ix_users_reset_token_hash`; expired rows are rejected in the API. |
| Reset email | HTTPS provider (Brevo/Resend) recommended; never put the code in the API response. |
| Login errors | the same generic message for unknown email and wrong password, so the API does not reveal which accounts exist. |
| Brute force | in-process throttle on forgot-password (one email per address per minute); login uses a dummy hash for unknown emails to reduce timing differences. |
| SQL injection | SQLAlchemy parameter binding; no string concatenation of user input into SQL. |
| CORS | `CORS_ORIGINS` is `*` for development; set the real web origin in production. |
| Photos | `/api/images/{filename}` requires a token and an ownership/approved-access check; unauthorized callers get `404`, not `403`, so the photo's existence is not revealed. |
| Logs | failed requests are written to `logs/errors.log` with method, path and user id, but not passwords or reset codes. |

## 6. Applying the roles to the Render database

The local roles are not automatically copied to Render. Run `database/roles.sql` once against the
Render database using its external connection string:

```powershell
psql "postgresql://USER:PASSWORD@HOST:5432/DBNAME" -f database/roles.sql
```

Then set a password for `kopragrade_app` in the Render SQL console and add the new `DATABASE_URL`
as a secret. Keep the owner URL available for migrations. Verify with the same `SET ROLE` checks
shown above.

## 7. Security limitations and next steps

- The app still uses the owner account in the delivered configuration. Switching to
  `kopragrade_app` is documented but intentionally left to the owner.
- The in-process forgot-password throttle resets when the API restarts. A production deployment
  with multiple workers should use Redis or a database table for rate limiting.
- The reset email delivery needs a verified sender and an API key (see
  `docs/email_delivery.md`). Until that is configured, the code falls back to the server log in
  development.
- Row-level security (RLS) is not enabled. Privacy is enforced in the API's access-control layer
  and tested by the access-request tests. RLS could be added later as defense in depth.
