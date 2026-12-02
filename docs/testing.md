# Testing

Every claim in this repository is backed by an automated test or a recorded manual check. This
document lists the test suites, how to run them, and the manual verification that a real device and
browser still need.

## 1. Summary

| Suite | Command | Result (2026-12-02) |
|---|---|---|
| Backend (pytest) | `pytest -q` in `backend/` with `TEST_DATABASE_URL` | **74 passed** |
| Flutter static analysis | `flutter analyze` in `frontend/` | **No issues found!** |
| Flutter tests | `flutter test` in `frontend/` | **27 passed** |
| Database roles | `SET ROLE` checks (see `docs/database_security.md`) | app writes, readonly denied, trigger blocks |
| Backup / restore | `pg_dump` + `pg_restore` into a throwaway database | counts matched (`access=17, images=132, results=132, samples=132, users=166`) |
| Live deploy | `GET https://kopragrade-api.onrender.com/api/health` | verified after deploy |

## 2. Backend tests

### 2.1 Setup

The suite runs against a **real PostgreSQL database**, never the development database. It also
refuses to run unless the database name ends in `_test`, because it truncates tables.

```powershell
cd backend
.venv\Scripts\activate

# Create the test database once (pgAdmin or psql):
#   CREATE DATABASE kopragrade_test;

$env:TEST_DATABASE_URL = "postgresql+asyncpg://postgres:YOUR_PASSWORD@localhost:5432/kopragrade_test"
python -m pytest -q
```

`conftest.py` sets `DATABASE_URL`, `JWT_SECRET`, the images folder and the model paths **before**
any test module is imported, so a module that imports `app.config` at collection time cannot fall
back to `backend/.env`. This was a real bug that produced 8 failures and wrote test rows into the
development database; it is now fixed and guarded.

The test database is created automatically if it does not exist; tables are truncated at the start
of the session.

### 2.2 What each file covers

| File | Tests | Focus |
|---|---|---|
| `test_auth_users.py` | 17 | Health, root page, model probe, error log, six-table schema, advanced objects, seeded grades, register/login/JWT, profile, unknown route/CORS |
| `test_grading.py` | 25 | Upload + save, PNG, low-confidence flag, private buyer scan, validation (missing/type/corrupt/size), rollback on failure, unique sample codes under parallel uploads, history filters, real Keras model, preprocessing, non-copra rejection, detector optional, detector crash |
| `test_access.py` | 9 | No access without approval, request/approve, reject/re-ask, private buyer scans, immediate revocation, authorized list, role protection, invalid targets |
| `test_password_flows.py` | 7 | Change password, same-password rejection, old sessions end, unknown-email response, reset flow, invalid code, expired code |
| `test_mailer.py` | 4 | Brevo HTTPS payload, Resend payload, log fallback, configuration flag |
| `test_copra_detection.py` | 6 | Missing detector, scoring, threshold override, wrong feature count, invalid artifacts, tiny feature model |

Total: **74 tests**.

### 2.3 Key assertions worth showing in the defense

- `test_database_has_exactly_the_six_tables_and_no_recommendations` — proves there is no
  `recommendations` table and no `buyer_permissions` table.
- `test_advanced_database_objects_exist` — proves the two views, function, procedure and trigger are
  created by `db_setup.py`.
- `test_fake_image_is_rejected_and_nothing_saved`,
  `test_model_crash_is_500_and_nothing_saved`,
  `test_not_copra_label_is_rejected_and_nothing_is_saved`,
  `test_missing_required_detector_is_503_and_nothing_saved` — prove rejected/failed gradings leave
  the row counts unchanged (transaction + cleanup).
- `test_sample_codes_are_unique_even_with_parallel_uploads` — proves the advisory lock and unique
  constraint.
- `test_revoking_access_is_immediate` — proves a revoked buyer loses access on the next request.
- `test_reset_password_flow` / `test_reset_password_rejects_an_expired_code` — prove the one-time,
  expiring reset code.
- `test_auto_prefers_brevo_https` / `test_resend_payload` — prove the HTTPS email request shape
  without sending a real email.

## 3. Flutter tests

```powershell
cd frontend
flutter analyze
flutter test
```

27 tests across 8 files:

| File | Tests | Focus |
|---|---|---|
| `widget_test.dart` | 2 | Opens sign-in when logged out; empty-form validation |
| `ui_smoke_test.dart` | 4 | Sign-in and registration on phone + wide layouts; farmer and buyer navigation |
| `register_flow_test.dart` | 1 | Successful sign-up returns to sign-in with a notification |
| `access_flow_test.dart` | 4 | Buyer request state, farmer approve/revoke, phone + wide layout |
| `history_filter_test.dart` | 2 | Search/grade/date filters, debounced search |
| `remember_email_test.dart` | 3 | Saved email restore, save on sign-in, clear when unticked |
| `scanner_logic_test.dart` | 8 | Scanner platform gate, steadiness, dark/empty frames, retry, frame reading |
| `validators_test.dart` | 3 | Email, password, image-kind validation |

The device-notification calls are best-effort and platform-guarded, so widget tests run without a
notification plugin. The **Profile → Notifications → Enable** button is the manual check.

## 4. Manual end-to-end checklist

Run this before a demo or a release. Check each item on a real device/browser.

### Farmer

- [ ] Register a new farmer; the welcome notification appears (phone) or the in-app message shows.
- [ ] Sign in.
- [ ] Upload a real copra photo → grade, confidence and recommendation appear.
- [ ] Scan with the camera on a phone → the same result.
- [ ] A non-copra photo (e.g. a person or food) is rejected with a clear message and is not saved.
- [ ] History shows the new grading; search, grade and date filters work.
- [ ] Open a grading and see the photo and details.
- [ ] Approve a buyer's request; the buyer can now see the farmer's records.
- [ ] Revoke the buyer; the buyer immediately loses access.
- [ ] Change the password; old sessions are asked to sign in again.

### Buyer

- [ ] Register and sign in.
- [ ] Browse farmers and send an access request.
- [ ] Before approval, no farmer photos/results are visible.
- [ ] After approval, the farmer's shared records are visible and filterable.
- [ ] Private buyer scans remain private to the buyer.

### Password reset

- [ ] On the sign-in screen, press **Forgot password?** and enter the account email.
- [ ] The API returns the same generic message for a known and an unknown email.
- [ ] With an email provider configured, the code arrives by email (see `docs/email_delivery.md`).
- [ ] The code works once; a wrong/expired code is rejected; the new password works and the old one
      does not.

### Notifications

- [ ] Phone: allow notifications, grade a photo, switch away, see the "Grading complete" notification.
- [ ] Web: Profile → Enable, allow the browser prompt, grade, see the browser notification.

### Deployment

- [ ] `GET /api/health` returns `status: ok`, both model flags `true`, and the email provider status.
- [ ] The web build loads from the deployed URL and can sign in and grade.

## 5. Database checks

```sql
-- Six base tables only
SELECT table_name FROM information_schema.tables
WHERE table_schema = 'kopragrade' AND table_type = 'BASE TABLE'
ORDER BY 1;

-- Advanced objects
SELECT table_name FROM information_schema.views WHERE table_schema = 'kopragrade';
SELECT routine_name FROM information_schema.routines WHERE routine_schema = 'kopragrade';

-- No removed tables
SELECT to_regclass('kopragrade.buyer_permissions');  -- NULL
```

Privilege checks and the exact output are in `docs/database_security.md`.

## 6. What automation does **not** cover

- The quality of the trained model on new real-world photos. The tests use a fake classifier and a
  tiny real model; accuracy needs a labelled evaluation set.
- A physical camera on every Android/iOS device. The scanner logic is unit-tested, but the camera
  plugin needs a real device.
- Real email delivery. The payload is tested with a captured HTTP call; delivery needs the owner's
  provider key (see `docs/email_delivery.md`).
- Remote push to a closed app (not implemented; local notifications are used instead — see
  `docs/notifications.md`).
- Load/performance testing at scale. The query plan and timings are in
  `docs/query_optimization.md`.

## 7. Continuous integration (optional)

The repository does not commit to a CI provider. A minimal GitHub Actions workflow would run:

```yaml
name: test
on: [push, pull_request]
jobs:
  backend:
    runs-on: ubuntu-latest
    services:
      postgres:
        image: postgres:18
        env: { POSTGRES_PASSWORD: postgres }
        ports: ["5432:5432"]
        options: >-
          --health-cmd pg_isready --health-interval 10s --health-timeout 5s --health-retries 5
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with: { python-version: "3.12" }
      - run: pip install -r backend/requirements-dev.txt
      - run: pytest -q
        working-directory: backend
        env:
          TEST_DATABASE_URL: postgresql+asyncpg://postgres:postgres@localhost:5432/kopragrade_test
  flutter:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with: { channel: stable }
      - run: flutter pub get
      - run: flutter analyze
      - run: flutter test
        working-directory: frontend
```

This is a template; it is not enabled in this deliverable because the repository has no CI secret
configuration and the team did not request one.
