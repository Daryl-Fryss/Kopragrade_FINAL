# Development Methodology

KopraGrade was built as a capstone project with an **iterative, incremental** process. Each
iteration produced a runnable system: requirements → design → implementation → automated tests →
manual demo → review → next iteration. This mirrors an Agile/Scrum rhythm without pretending to
have a full enterprise ceremony.

## 1. Why iterative

The riskiest parts were not the CRUD screens: they were the machine-learning grading quality, the
privacy rules between farmers and buyers, and deployment on a host with an ephemeral filesystem.
An iterative approach let the team test those risks early and adjust the design before polishing the
UI.

The repository history shows the increments: authentication and password flows, ONNX inference and
photo storage in PostgreSQL, serving the Flutter web build from FastAPI, UI redesigns, history
search, dashboard totals, and finally the rubric-completion work (database roles, advanced SQL,
email delivery, notifications, documentation).

## 2. Phases

| Phase | Main activities | Deliverables |
|---|---|---|
| **1. Requirements** | Identify actors (farmer, buyer), the grading workflow, privacy rules, and the IT 108/110/120 rubric requirements. | User stories, acceptance criteria, API sketch, rubric checklist |
| **2. Data design** | Model users, samples, images, grades, results and access requests; choose keys and constraints; normalize to 3NF/BCNF. | `database/schema.sql`, ERD, data dictionary, normalization write-up |
| **3. Backend** | FastAPI routers, SQLAlchemy models, JWT auth, bcrypt, image validation, ONNX inference, copra detector, privacy checks. | `backend/app/`, automated tests |
| **4. Frontend** | Flutter screens for login, registration, grade/scan, history, access requests, profile; Riverpod state; responsive layout. | `frontend/lib/`, widget tests, web build, APK |
| **5. Database depth** | Views, function, procedure, trigger, reporting queries, EXPLAIN, roles/GRANT/REVOKE, backup/restore. | `database/advanced.sql`, `database/queries.sql`, `database/roles.sql`, evidence docs |
| **6. Hardening** | Email delivery, device notifications, error handling, health checks, deployment config. | Mailer, notification service, `render.yaml`, docs |
| **7. Verification** | Backend tests, Flutter analyze/test, manual end-to-end demo, restore test, live deploy check. | `docs/testing.md`, passing suites, deployed URL |
| **8. Documentation & defense** | README, ERD, data dictionary, normalization, transactions, optimization, security, maintenance, methodology, defense guide, collaboration log. | `docs/` and updated `README.md` |

## 3. Requirements traceability

| Requirement | Where it is implemented | How it is verified |
|---|---|---|
| Farmers upload/scan copra and receive a grade | `backend/app/routers/classification.py`, `frontend/lib/screens/upload_screen.dart`, `scan_screen.dart` | `test_grading.py`, widget tests, manual upload |
| Only copra photos are graded | `backend/app/services/copra_detection.py` | detector tests, rejected-photo tests |
| Farmers control buyer access | `backend/app/routers/access.py`, Access screen | `test_access_flow.py` (backend + Flutter) |
| Passwords are hashed | `backend/app/security.py`, `users.password` | register/login tests |
| Forgot password works | `auth.py`, `services/mailer.py` | `test_password_flows.py`, `test_mailer.py` |
| Database is normalized and documented | `database/schema.sql`, `docs/data_dictionary.md`, `docs/normalization.md` | schema tests, review |
| Advanced SQL objects exist | `database/advanced.sql` | `test_advanced_database_objects_exist` |
| Least-privilege roles | `database/roles.sql` | `SET ROLE` verification (docs/database_security.md) |
| Queries are optimized | indexes + `database/queries.sql` | `EXPLAIN (ANALYZE, BUFFERS)` evidence |
| Backup can be restored | `pg_dump`/`pg_restore` procedure | restore test with matching counts |
| Device notification exists | `frontend/lib/core/device_notifications.dart` | manual phone/browser test, profile button |
| App is deployed | Render + `render.yaml` | live `/api/health`, login, grading |

## 4. Design decisions

| Decision | Reason | Trade-off |
|---|---|---|
| Flutter for web and mobile | One Dart codebase for the deliverable; native APK is requested. | Web camera limitations; some plugins are platform-specific. |
| FastAPI + SQLAlchemy async | Clear REST contracts, automatic OpenAPI docs, async I/O. | Async session handling needs discipline. |
| PostgreSQL with schema `kopragrade` | Strong constraints, transactions, views/procedures/triggers for IT 108. | Requires a running PostgreSQL for full tests. |
| ONNX model served inside FastAPI | No separate model microservice; simpler deployment. | The model file is large and must be present at startup. |
| Copra detector as a gate | Prevents a dog/food photo from receiving a fake drying grade. | If the detector is missing, grading is unavailable by design. |
| Photos stored in `copra_images.data` | Survives a stateless free host with an ephemeral disk. | Database size grows with photos. |
| `access_requests` instead of a separate permissions table | One row per farmer/buyer pair with a status is enough. | The row is updated rather than append-only. |
| Local notifications instead of FCM | No Firebase credentials were available; a working local feature is better than a broken remote one. | Not remote push to a closed app. |
| HTTPS email providers | Render blocks SMTP ports; HTTPS works on port 443. | Requires a provider API key and verified sender. |

## 5. Testing strategy

- **Backend:** pytest with a real PostgreSQL test database, a fake classifier for speed, and
  separate tests for the real detector/model loading. Tests cover happy paths, validation,
  privacy, rollback, expired tokens, and provider payloads.
- **Frontend:** `flutter analyze` for static errors and widget tests for navigation, validation,
  registration, access flow, history filters, and responsive layout.
- **Database:** schema tests, advanced-object tests, privilege checks with `SET ROLE`, restore test.
- **Manual:** one end-to-end grading, one buyer request/approval/revocation, one password reset,
  one notification, one live health check.

The test database is never the development database. `tests/conftest.py` refuses to run unless
`TEST_DATABASE_URL` ends in `_test`, because the suite truncates tables.

## 6. Risk management

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Model gives poor grades | Medium | High | Train with real copra photos; show confidence; flag low confidence; detector gate. |
| Photo rejected wrongly | Medium | Medium | Detector threshold tuning; clear error message; retry guidance. |
| Buyer sees private records | Low | High | Server-side permission check on every read; denial returns 404; tests. |
| Email not delivered | High until key is set | Medium | HTTPS provider support; health endpoint reports configuration; log fallback for dev. |
| Free host sleeps / disk resets | High | Medium | Photos stored in DB; health check warms the service; documented. |
| Test run touches real data | Low | High | Separate test DB, `_test` name guard, pre-collection env setup. |
| Lost data | Low | High | `pg_dump` backups, restore test, documented RPO/RTO. |

## 7. Ethics and privacy

- Farmer records are private by default. A buyer must request access and the farmer must approve;
  the farmer can revoke at any time.
- Photos are served only through an authenticated endpoint; unauthorized callers get 404.
- Passwords are bcrypt hashes; reset codes are stored only as hashes.
- The app does not collect location, contacts, or device identifiers.
- The model is a decision aid, not a replacement for a trained copra grader. The UI shows a
  confidence score and a "needs review" flag.
- The documentation states clearly that the current model may be a demo model until trained on
  real data.

## 8. Limitations and future work

- Remote push (FCM) is not implemented; local notifications are.
- Password-reset delivery needs the owner's provider key and verified sender.
- The app still connects as the database owner; the least-privilege role is ready but the switch
  is an owner decision.
- Row-level security is not enabled; privacy is enforced in the API.
- The forgot-password throttle is in-process; a multi-worker deployment should use Redis/DB.
- The demo model's accuracy is limited by the training data.
- Automated UI tests do not replace a real-device camera test.

## 9. Tools

Git/GitHub, VS Code, Python 3.12, FastAPI, SQLAlchemy, asyncpg, PostgreSQL 18, pgAdmin, pytest,
Flutter 3.47 / Dart 3.13, Riverpod, Dio, TensorFlow/Keras, ONNX Runtime, OpenCV, Pillow, Render,
Brevo/Resend (HTTPS email), and the in-app browser/Android emulator for manual checks.
