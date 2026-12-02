# KopraGrade

A farmer takes a photo of dried copra. The app first checks that the photo really contains
copra, then grades it as **Well-Dried**, **Moderately Dried** or **Poorly Dried**, shows a
**confidence score** and a **recommendation**, and keeps a history.

**Farmer records are private by default.** A buyer sees no photos or grading results until the
farmer approves an access request. Farmers can approve, reject and revoke buyers at any time.

```
Flutter app (web / Android / iOS)
        |  HTTP + JSON  (JWT token)
        v
FastAPI  (ONE Python application, port 8000)
   |-- login, roles (farmer / buyer)
   |-- access requests + permission checks on every record and photo
   |-- image check + preprocessing (Pillow + OpenCV)
   |-- stage 1: copra-presence detector (is this copra at all?)
   |-- stage 2: MobileNetV2 quality model (TensorFlow/Keras trained, ONNX Runtime), inside FastAPI
   |-- saves photos to  uploaded_images/  and to PostgreSQL (bytea)
   v
PostgreSQL  (database kopragrade_db, schema kopragrade)
```

## Technology stack

| Part | What is used |
|---|---|
| Frontend | Flutter (web + mobile), Dart 3, Riverpod 2.x (`flutter_riverpod`), Dio 5.8+, `image_picker`, `camera`, `shared_preferences` (login token), `flutter_local_notifications` (device alerts), `intl` |
| Backend | FastAPI, Python, Uvicorn, REST API, SQLAlchemy + asyncpg, JWT (PyJWT), bcrypt, UploadFile, python-dotenv, CORS middleware |
| Database | PostgreSQL 16 / 18, schema `kopragrade`, 6 tables (including `access_requests`), 2 views, 1 function, 1 procedure, 1 trigger, 2 roles |
| Image processing | OpenCV + Pillow, on the server, photos in `uploaded_images/` (and a copy in the database) |
| Machine learning | TensorFlow/Keras, MobileNetV2 transfer learning + a copra-presence detector, scikit-learn for training/evaluation, runs inside FastAPI |
| Email | Brevo or Resend HTTPS API (works on Render), SMTP and log fallbacks for local development |
| Tools | Git, GitHub, VS Code, pgAdmin, pip, Flutter SDK, Postman |

## Documentation index

All evidence for the IT 108 / IT 110 / IT 120 rubric lives in `docs/`:

| Document | What it proves |
|---|---|
| [`docs/erd.md`](docs/erd.md) + [`docs/erd.png`](docs/erd.png) | Entity relationship diagram generated from the real schema |
| [`docs/data_dictionary.md`](docs/data_dictionary.md) | Every table, column, type, constraint and index |
| [`docs/normalization.md`](docs/normalization.md) | 1NF → 2NF → 3NF → BCNF analysis |
| [`docs/transactions.md`](docs/transactions.md) | ACID, the grading transaction, concurrency, a live `ROLLBACK` demo |
| [`docs/query_optimization.md`](docs/query_optimization.md) | Joins, subquery, CTE, window function, real `EXPLAIN (ANALYZE, BUFFERS)` |
| [`docs/database_security.md`](docs/database_security.md) | GRANT/REVOKE, least-privilege roles, verified `SET ROLE` output |
| [`docs/backup_recovery.md`](docs/backup_recovery.md) | `pg_dump`/`pg_restore` procedure and a real, matching restore test |
| [`docs/maintenance.md`](docs/maintenance.md) | Health checks, vacuum/analyze, index health, incident runbook |
| [`docs/email_delivery.md`](docs/email_delivery.md) | End-to-end password-reset email design, providers, setup, status |
| [`docs/notifications.md`](docs/notifications.md) | Device notifications: triggers, platforms, testing, limits |
| [`docs/testing.md`](docs/testing.md) | Every automated suite, counts, and the manual checklist |
| [`docs/methodology.md`](docs/methodology.md) | Development process and requirements traceability |
| [`docs/defense_guide.md`](docs/defense_guide.md) | A defense script with claims, proof and likely questions |
| [`docs/collaboration.md`](docs/collaboration.md) | Git workflow, review checklist, contribution log |

## Screenshots

| Grade | Access | History | Profile |
|---|---|---|---|
| ![Grade](docs/screenshots/01-Grade.png) | ![Access](docs/screenshots/02-Access.png) | ![History](docs/screenshots/03-History.png) | ![Profile](docs/screenshots/04-Profile.png) |

## Folders

| Folder | What is inside |
|---|---|
| `database/` | `schema.sql` (the 6 tables), `seed.sql` (the 3 quality classes), `advanced.sql` (views, function, procedure, trigger), `roles.sql` (GRANT/REVOKE), `queries.sql` (reporting + `EXPLAIN`) |
| `backend/` | The FastAPI application (`app/`), tests (`tests/`), `requirements.txt`, `.env.example`, `model/` (the grade model and `copra_detector.json` go here) |
| `training/` | `train_model.py` (quality model), `train_copra_detector.py` (copra detector), `download_coco_negatives.py` (sample non-copra photos), `make_demo_model.py`, `model_def.py` |
| `frontend/` | The Flutter app |
| `docs/` | ERD, data dictionary, normalization, transactions, optimization, security, backup, maintenance, email, notifications, testing, methodology, defense, collaboration |
| `uploaded_images/` | Copra photos saved by the API |

## What was tested, and what was not

- **Backend, for real:** PostgreSQL 18.6, **74 pytest tests pass** against a separate `_test` database. They
  cover grading, privacy/access requests, login/roles/JWT, password reset, photo upload and saving, rollback
  when something fails, the Keras/ONNX model loading, the copra detector gate, and the email provider payloads.
  Python 3.12, TensorFlow 2.21 (Keras 3), FastAPI, SQLAlchemy 2.1.
- **Database, for real:** schema and advanced objects created by `db_setup.py`; roles `kopragrade_app` /
  `kopragrade_readonly` verified with `SET ROLE`; the protecting trigger verified; a `pg_dump`/`pg_restore`
  restore test matched row counts; `EXPLAIN (ANALYZE, BUFFERS)` captured.
- **Flutter app:** `flutter analyze` reports **no issues** and **27 tests pass**. The app was run on a real
  Android phone for the screenshots; the web build is served by the deployed API.
- **Device notifications:** local notifications (not Firebase push) are wired on Android, iOS and web. They were
  checked manually with the Profile → Notifications → Enable button. See [`docs/notifications.md`](docs/notifications.md).
- **Password-reset email:** the full flow is implemented and tested. Real delivery still needs an email-provider
  API key and a verified sender; Render's free plan blocks SMTP, so Brevo/Resend over HTTPS is used. See
  [`docs/email_delivery.md`](docs/email_delivery.md).
- **Not a trained production model yet.** Until you train with your own copra photos, the model here is a demo
  and its answers are **not real**.

---

# Setup guide (step by step)

Do the steps in order. Commands are for **Windows (Command Prompt or VS Code terminal)** first;
Mac/Linux differences are written next to them.

## Step 0: Install the tools (one time)

1. **Python 3.12** (64-bit) from python.org. On Windows tick **"Add python.exe to PATH"** during install.
   Check: `python --version`
   > TensorFlow does not support the newest Python versions right away. Use **3.12** (3.11 also works).
2. **PostgreSQL 16 or 18** from postgresql.org. Remember the password you give to the `postgres` user.
   It also installs **pgAdmin**.
3. **Flutter SDK** from flutter.dev (it includes Dart 3). Run `flutter doctor` and fix what it complains about.
4. **Git** and **VS Code** (with the Flutter and Python extensions). **Postman** is optional, for testing the API.

## Step 1: Backend (FastAPI)

Open a terminal in the project folder, then:

```
cd backend
python -m venv .venv
.venv\Scripts\activate
```
(Mac/Linux: `source .venv/bin/activate`.) You should now see `(.venv)` at the start of the line.
**Every time you open a new terminal for the backend, activate it again.**

```
pip install -r requirements.txt
```
This downloads TensorFlow, so it can take several minutes. Wait until it finishes.

Create your settings file:
```
copy .env.example .env
```
(Mac/Linux: `cp .env.example .env`.) Open `backend/.env` in VS Code and change **two** things:

1. `DATABASE_URL`: replace `YOUR_PASSWORD` with your PostgreSQL password.
   If the password contains `@ : / # ?` write them as `%40 %3A %2F %23 %3F`.
2. `JWT_SECRET`: run this command and paste its output (a long random text):
   ```
   python -c "import secrets; print(secrets.token_hex(32))"
   ```
Do not use quotes. Do not share or upload `.env` (it is already in `.gitignore`).

## Step 2: Create the database

Still in `backend` with `(.venv)` active:
```
python -m app.db_setup
```
It prints `Database ready. Quality classes: Well-Dried, Moderately Dried, Poorly Dried`.
It creates the database, the schema `kopragrade`, the 6 tables, then runs `advanced.sql` (2 views, a
function, a procedure and the reference-data trigger). It is safe to run again.

Optional least-privilege roles (GRANT/REVOKE) are in `database/roles.sql`. Run them once with the owner:

```powershell
& "C:\Program Files\PostgreSQL\18\bin\psql.exe" -h localhost -U postgres -d kopragrade_db -f ..\database\roles.sql
```

The app still connects as `postgres` by default. Switching `DATABASE_URL` to `kopragrade_app` is an
optional hardening step documented in [`docs/database_security.md`](docs/database_security.md); do it
after a backup and with the database owner's approval.
In **pgAdmin** you can look: `kopragrade_db > Schemas > kopragrade > Tables`.

## Step 3: Get a model

The API needs a model file to grade photos. Pick **one**:

**A) Quick demo model (to test the whole app today).** Results are NOT real.
```
cd ..\training
python make_demo_model.py
cd ..\backend
```
The first run downloads the MobileNetV2 weights (needs internet).

**B) Real model (when you have your copra photos).** Arrange the photos like this inside `training/`:
```
training/dataset/train/Well-Dried/...jpg
training/dataset/train/Moderately Dried/...jpg
training/dataset/train/Poorly Dried/...jpg
training/dataset/val/...   (same three folders)
training/dataset/test/...  (same three folders)
```
Keep all photos of the same copra sample inside the same split (train, val or test).
Then:
```
cd ..\training
python train_model.py
cd ..\backend
```
At the end it prints a confusion matrix and a report (scikit-learn). Mistaking Well-Dried for Poorly Dried
(or the reverse) is the worst mistake, so check those cells. It saves the model into `backend/model/`.

**C) Train the copra detector (needed before the app will grade).** The detector answers the earlier
question *"is this a photo of copra at all?"* so unrelated objects are rejected instead of being given a
fake drying grade. It reuses the feature layer of the grade model, so train the grade model first.
```
cd ..\training
python download_coco_negatives.py
python train_copra_detector.py
cd ..\backend
```
The first script downloads a balanced sample of unrelated COCO photos (people, animals, vehicles, food,
streets...) to `%TEMP%\kopra_coco\negatives` (about 240 MB of annotations + ~1,000 photos, once).
You can also point `--negatives` at any folder of non-copra JPG/PNG photos. The second script prints
positive recall (real copra accepted) and negative rejection (unrelated photos refused), and saves
`backend/model/copra_detector.json`. Restart the API afterwards.

> Without a grade model the API still starts. Login, access requests and history work, but grading answers
> "The grading model is not available" and `/api/health` explains why.
>
> Without `copra_detector.json` the API refuses to grade with a 503 by default, because a grade without
> copra detection would be a guess. For development only you may set `COPRA_DETECTION_REQUIRED=false`;
> never leave that on for real use.

## Step 4: Start the API

In `backend`:
```
uvicorn app.main:app --reload
```
The `app` package only exists inside `backend`, so running that exact command from the repository root fails
with `ModuleNotFoundError: No module named 'app'`. From the root, use one of these instead:
```
uvicorn app.main:app --reload --app-dir backend
start_backend_dev.bat
```
Look for `KopraGrade API is ready`. Then open in your browser:
- http://localhost:8000/api/health shows `"status":"ok"`, `"model_loaded":true` and `"copra_detector_loaded":true`
- http://localhost:8000/docs is a page where you can try every endpoint

Leave this terminal running. (Stop with `Ctrl + C`.)

## Step 5: Start the Flutter app

Open a **second** terminal:
```
cd frontend
flutter create --platforms=web,android,ios .
flutter pub get
flutter run -d chrome
```
- `flutter create ... .` (note the dot) is needed **once**: it adds the platform folders and keeps our code.
- For an **Android emulator**: `flutter run`. The emulator reaches your computer at `10.0.2.2` (already the default).
- For a **real phone** on the same Wi-Fi, use your computer's IP address:
  `flutter run --dart-define=API_BASE_URL=http://YOUR_PC_IP:8000`
  Windows Firewall must allow port 8000, and the backend must listen on all addresses:
  `uvicorn app.main:app --host 0.0.0.0 --port 8000`

**Android:** while the API uses plain `http://`, add `android:usesCleartextTraffic="true"` to the `<application>` tag in
`frontend/android/app/src/main/AndroidManifest.xml`, and add
`<uses-permission android:name="android.permission.INTERNET"/>` above it (needed for release builds).

**iOS:** add `NSCameraUsageDescription` (needed by **Scan Copra**) and `NSPhotoLibraryUsageDescription` (each with a short text) to `ios/Runner/Info.plist`.

**Android:** `tools/prepare_android.py` (run by `build_apk`) adds the `CAMERA` permission that **Scan Copra** needs. If you build by hand, add `<uses-permission android:name="android.permission.CAMERA"/>` too.

## Step 6: Try it

1. Create a **Farmer** account. After the sign-up succeeds the app shows the notification
   **"You are registered!"** and goes back to the sign-in screen, where you log in with the new
   email and password.
2. On the **Grade** tab choose a photo (JPG or PNG, max 5 MB) and press **Grade this copra**.
   The app shows *Checking image for copra...* and then *Grading quality...*. A photo without copra
   is refused with **"Copra Not Detected!"** and is not saved.
3. You see the grade, confidence and recommendation. The **History** tab lists your gradings.
4. Create a **Buyer** account (use another email). Buyers have **no access** to anybody's records at
   first. On the **Farmers** tab the buyer sends an access request.
5. Log back in as the farmer, open **Access**, and approve or reject the request. Once approved, the
   buyer sees that farmer's gradings and photos under **Gradings → Farmers**. Revoking works immediately.
6. A buyer can also grade copra from the **Scan** tab. Those scans belong to the buyer, are listed under
   **Gradings → My samples**, and are private: no other buyer and no farmer can open them.

## Scan Copra (phones) and Upload Photo (everywhere)

The **Grade** tab changes with the device (buyers have the same screen on their **Scan** tab):

| Device | Buttons |
|---|---|
| Phone (Android / iPhone, app or mobile browser) | **Scan Copra** and **Upload Photo** |
| PC / laptop (Windows, macOS, Linux browser or desktop app) | **Upload Photo** only. The scanner is not built at all. |

**Scan Copra** opens the live camera with a frame. When the camera is held steady for about a second, it takes
**one** photo and sends it to the same `POST /api/classification/predict` as Upload Photo, so the same model, the same
`LOW_CONFIDENCE_THRESHOLD` / `REJECT_BELOW_CONFIDENCE` rules and the same history are used. The **Capture** button is
always there if automatic capture does not trigger. The "hold steady" check only decides *when* to take the photo; it
does not grade anything. A photo the backend rejects (**"Copra Not Detected!"**) saves nothing, and the scanner
waits for the camera to move before trying again. Only one request runs at a time, and the camera is released when you
leave the screen, put the app in the background or open a result.

Notes: on the **web** the camera only works on `https://` or `localhost`, and browsers cannot stream frames here, so
you use the Capture button. Automatic capture needs the Android/iPhone app.

## Device notifications

The app raises a **local device notification** when a grading finishes (Upload or Scan), when an account
is created, and from a test button. This is not Firebase remote push — no Firebase project or server key is
required — and it works on Android, iOS and the web.

- Phones ask for notification permission on first start. The web only allows the prompt after a user action,
  so use **Profile → Notifications → Enable**.
- If permission is denied or the browser does not support it, grading and login still work; only the system
  alert is skipped.
- Notifications contain only the grade and confidence, never the photo, email or password.

See [`docs/notifications.md`](docs/notifications.md) for the honest scope (local, not remote push) and the
upgrade path to FCM.

## Password reset by email

The sign-in screen has **Forgot password?**. The API creates a one-time code, stores only its SHA-256 hash
with an expiry, and sends the code through the configured channel. A successful reset changes the password
and invalidates every old login.

Delivery uses **Brevo or Resend over HTTPS** because Render's free plan blocks outbound SMTP ports. Add these
in Render → Environment (or `backend/.env`) and redeploy:

```
EMAIL_PROVIDER=auto
BREVO_API_KEY=xkeysib-...
EMAIL_FROM=your-verified-sender@example.com
EMAIL_FROM_NAME=KopraGrade
LOG_RESET_CODES=false
```

`GET /api/health` reports the active provider and whether it is configured. Without a key, development falls
back to the log (`LOG_RESET_CODES=true`); that is **not** real delivery. Full setup and troubleshooting are in
[`docs/email_delivery.md`](docs/email_delivery.md).

## Database backup

Take a compressed dump before a demo or a schema change:

```powershell
$env:PGPASSWORD = "YOUR_POSTGRES_PASSWORD"
& "C:\Program Files\PostgreSQL\18\bin\pg_dump.exe" -h localhost -U postgres -d kopragrade_db -Fc -f backups\kopragrade.dump
```

Restore into a **throwaway** database, verify row counts, then drop it. The exact procedure and the recorded
restore test are in [`docs/backup_recovery.md`](docs/backup_recovery.md). Backup files contain real user data
and are not committed to Git.

## Step 7: Run the automated tests (optional)

In `backend`:
```
pip install -r requirements-dev.txt
set TEST_DATABASE_URL=postgresql+asyncpg://postgres:YOUR_PASSWORD@localhost:5432/kopragrade_test
pytest
```
(Mac/Linux: `export TEST_DATABASE_URL=...`.) The test database is created automatically.
**The database name must end in `_test`** — the suite truncates its tables and refuses to run
against your real database. The expected result is **74 passed**. For the Flutter side:

```
cd frontend
flutter analyze
flutter test
```

The expected result is **no issues** and **27 passed**. Full details and the manual checklist are in
[`docs/testing.md`](docs/testing.md).

---

# REST API

All bodies are JSON except the photo upload. **Every error looks like `{ "error": "message" }`.**
Send `Authorization: Bearer <token>` on everything except register, login and health.

| Method | Endpoint | Who | Purpose |
|---|---|---|---|
| POST | `/api/auth/register` | anyone | `name, email, password (8+), role (farmer/buyer)` -> 201 + user |
| POST | `/api/auth/login` | anyone | `email, password` -> `token` + user |
| POST | `/api/classification/predict` | **farmer / buyer** | multipart field `image` (JPG/PNG, max 5 MB) -> copra detection then 201 + grading |
| GET | `/api/gradings/{id}` | owner / **approved** buyer | one grading |
| GET | `/api/history` | owner / **approved** buyer | list; filters `grade`, `from`, `to` (YYYY-MM-DD), `limit`, `offset`; buyers also use `scope=own` (private scans) or `scope=farmers` (shared records) |
| GET | `/api/access/farmers?q=` | buyer | farmer directory (names only, never records) |
| POST | `/api/access/requests` | buyer | `farmer_id, message?` -> 201 + pending request |
| GET | `/api/access/requests` | buyer | the buyer's own outgoing requests |
| GET | `/api/access/incoming` | farmer | requests addressed to this farmer |
| GET | `/api/access/buyers` | farmer | buyers who currently have approved access |
| POST | `/api/access/requests/{id}/respond` | farmer (owner) | `action: approve` or `reject` |
| POST | `/api/access/requests/{id}/revoke` | farmer (owner) | revoke an approved buyer immediately |
| DELETE | `/api/access/buyers/{buyerId}` | farmer (owner) | the same revocation, by buyer id |
| GET | `/api/access/summary` | logged in | pending/approved counters for the app badge |
| GET | `/api/images/{filename}` | owner / **approved** buyer | one protected photo (otherwise 404) |
| GET | `/api/users/me` | logged in | current profile |
| PUT | `/api/users/me` | logged in | update `name`, `contact` |
| GET | `/api/health` | anyone | server, model and detector check |
| GET | `/` | anyone | a small start page, so opening the server address is not a 404 (HTML) |
| GET | `/api` | anyone | the list of the API addresses above |
| GET | `/health`, `/healthz` | anyone | the same answer as `/api/health` (the names health checkers use) |

Everything is JSON except the photo upload and the start page at `/`.
Two more addresses are only there so no tool logs a 404: `/favicon.ico` (the icon the browser
asks for) and `/v1/models`, which answers an empty model list because this server is not an LLM.

Status codes: 400 invalid input, 401 not logged in, 403 wrong role or no approved access, 404 not found
(also used for a photo you may not see), 409 duplicate/answered access request or email already used,
413 image too large, 415 not a real JPG/PNG, 422 unreadable image or **no copra detected**,
503 grading model or copra detector not available (nothing is saved).

**Testing with Postman:** 1) POST `/api/auth/login` with a JSON body and copy the `token`.
2) For the next requests open the **Authorization** tab, choose **Bearer Token**, paste it.
3) For the upload choose **Body > form-data**, add a key named `image`, change its type to **File**, pick a photo.

## How one grading flows

1. The farmer picks a photo. The app checks type, size and the file header.
2. `POST /api/classification/predict`: FastAPI checks the token and the **farmer** role, and checks the file again.
3. **Preprocessing:** Pillow opens the photo, fixes phone rotation and converts to RGB; OpenCV resizes to 224 x 224.
4. **Stage 1 — copra detection:** the model's MobileNetV2 feature layer feeds a small detector trained on real
   copra photos and unrelated COCO photos. If the photo is not copra, the API stops here with 422 and saves nothing.
   The farmer sees: *"Copra Not Detected! The uploaded image does not appear to contain copra. Please upload a
   clear image of dried copra and try again."*
5. **Stage 2 — quality:** only after detection succeeds, the MobileNetV2 quality head gives a probability for
   each drying class. The best class is the **quality classification**; its probability (0-100) is the
   **confidence score**. A "Not Copra" output or a score below `REJECT_BELOW_CONFIDENCE` is rejected too.
6. In **one transaction** the API saves `copra_samples` (code like `COPRA-2026-001`), `copra_images`
   (the path `uploaded_images/<random>.jpg`) and `classification_results`. If anything fails, nothing is saved
   and the photo is deleted.
7. The app opens the result screen. Confidence under 70 is flagged **"needs review"**.
8. Farmers see their own records. A buyer sees their own private scans plus a farmer's records only while
   that farmer has an approved access request. Every history query, grading detail and photo download repeats
   this permission check on the server.

The **recommendation** text is made by the API from the grade each time. It is **not stored in the database**.

## Database

Schema `kopragrade` with exactly 6 tables: `users`, `copra_samples`, `copra_images`, `quality_classes`,
`classification_results`, `access_requests`. The `password` column stores a **bcrypt hash**, never the real
password. `access_requests` has one row per farmer/buyer pair with status `pending`, `approved`, `rejected` or
`revoked`; only `approved` grants access. The SQL is in `database/schema.sql`.

## Settings you may want to change (`backend/.env`)

| Setting | Meaning |
|---|---|
| `LOW_CONFIDENCE_THRESHOLD` | Below this confidence (0-100) a result is flagged "needs review" (default 70) |
| `REJECT_BELOW_CONFIDENCE` | Below this confidence (0-100) the photo is rejected with the "Copra Not Detected!" message and nothing is saved (default 50, 0 = off) |
| `MAX_UPLOAD_MB` | Largest photo accepted (default 5; the Flutter app uses the same 5 MB in `lib/core/config.dart`) |
| `COPRA_DETECTOR_PATH` | Detector file (default `model/copra_detector.json`) |
| `COPRA_DETECTION_REQUIRED` | `true` = refuse to grade when the detector is missing (default, recommended). `false` = development only |
| `COPRA_DETECT_THRESHOLD` | Optional probability override (0-1). Empty/0 uses the threshold stored in the detector file |
| `CORS_ORIGINS` | `*` while developing. For a real website list its address, for example `https://myapp.example.com` |
| `JWT_EXPIRE_MINUTES` | How long a login lasts (default 1440 = 1 day) |
| `APP_TIMEZONE` | Used for the history date filter (default `Asia/Manila`) |
| `EMAIL_PROVIDER` | `auto` (default), `brevo`, `resend`, `smtp` or `log` |
| `BREVO_API_KEY` / `RESEND_API_KEY` | Provider key for HTTPS password-reset email |
| `EMAIL_FROM` / `EMAIL_FROM_NAME` | Verified sender address and display name |
| `PASSWORD_RESET_MINUTES` | How long a reset code is valid (default 30) |
| `LOG_RESET_CODES` | `true` only in development; must be `false` in production |

## Common problems

| Message or problem | What to do |
|---|---|
| `Missing required setting JWT_SECRET` | You did not create `backend/.env`, or JWT_SECRET is still the example text (Step 1). |
| `wrong PostgreSQL user or password` | Fix the password in `DATABASE_URL`. |
| `cannot reach PostgreSQL` | PostgreSQL is not running, or the port in `DATABASE_URL` is wrong (default 5432). |
| `pip install` fails on tensorflow | Check `python --version` is 3.12 (or 3.11) and 64-bit. |
| `The grading model is not available` | Do Step 3A/3B, then restart the API. Check `/api/health`. |
| `Copra detection is not available right now` | Train the detector (Step 3C) so `backend/model/copra_detector.json` exists, then restart. For development only, set `COPRA_DETECTION_REQUIRED=false`. |
| A valid copra photo is rejected | Retrain the detector with more of your own photos (`--negatives` can include any non-copra pictures) and check the printed positive recall. You can also lower `COPRA_DETECT_THRESHOLD` slightly. |
| Flutter: "Cannot reach the server" | Is `uvicorn` running? Android emulator must use `10.0.2.2`; a phone needs your PC IP (Step 5). |
| Photos do not show in the app | Photos are private now; `/api/images/<file>` needs the owner's or an approved buyer's token. Check the app, `/docs`, or `/api/health` instead of opening the URL directly. |
| Everything is graded with low confidence | You are using the demo model. Train a real one (Step 3B). |
| A `404` (or any error) keeps appearing in the terminal | Open `logs/errors.log` (project folder): every failed request is written there with the address, who asked for it and when. |
| TensorFlow warnings fill the terminal on start-up | They are switched off on purpose in `backend/app/services/classifier.py` (`TF_CPP_MIN_LOG_LEVEL`, `TF_ENABLE_ONEDNN_OPTS`); only real errors are printed. |

## Decisions to review with your instructor

- **Class descriptions** (`database/seed.sql`) and **recommendation wording**
  (`backend/app/services/grading_rules.py`) are drafts. Have someone who knows copra grading check them.
- **Farmer records are private by default.** A buyer must request access and the farmer must approve it; the
  permission checks live in `backend/app/services/access_control.py` and are used by history, grading details
  and photos. Change the rules there if your cooperative needs a different policy.
- **A buyer's own scans are private to that buyer.** Ownership is checked before the role, so a buyer's
  samples never appear to farmers or other buyers. Buyers get two separate history lists
  (`scope=own` and `scope=farmers`) so private scans never mix with shared farmer records.
- **Photos are never public.** `/api/images/{filename}` requires a token and checks the same permission; an
  unauthorized caller gets 404 so the endpoint does not reveal that a photo exists.
- **The copra detector is a gate, not a grade.** It only decides whether quality grading may run. A missing
  detector gives 503 by default instead of guessing a drying class.
- The `users` table has extra columns (`name`, `email`, `role`, `contact`) needed for login and profiles.

## Release artifact (2026-12-02)

| Item | Value |
|---|---|
| Live API | `https://kopragrade-api.onrender.com` |
| Live web app | `https://kopragrade-api.onrender.com/` |
| APK | `frontend/build/app/outputs/flutter-apk/app-release.apk` |
| APK size | 57,810,751 bytes (55.1 MB) |
| APK SHA-256 | `D5485D7EE3BB49EEDB9FFE9355DB7CE3D880BBF03111CF7C2A811066ACEDE52F` |
| Signed with | debug key (capstone demo only) |

The APK is built for the live server:
`build_apk.bat https://kopragrade-api.onrender.com`.

## Current limitations (stated honestly)
| Area | Limitation | How to finish it |
|---|---|---|
| Password-reset email | No provider API key in the repository; the local Gmail SMTP password is not a valid app password and Render blocks SMTP | Add `BREVO_API_KEY` / `RESEND_API_KEY` and a verified `EMAIL_FROM`; see `docs/email_delivery.md` |
| Notifications | Local device notifications, not Firebase remote push to a closed app | Add Firebase credentials and a `device_tokens` table; see `docs/notifications.md` |
| Database role | App connects as `postgres`; least-privilege roles exist and are verified | Switch `DATABASE_URL` to `kopragrade_app` after a backup; see `docs/database_security.md` |
| Model accuracy | The demo model's answers are not real until trained on real copra photos | Train with `training/train_model.py` |
| APK signing | The APK uses the debug key | Create a release keystore for the Play Store |
| Rate limiting | Forgot-password throttle is in-process (one worker) | Use Redis or a database table for multi-worker deployments |
