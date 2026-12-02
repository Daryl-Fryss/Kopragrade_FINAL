# Collaboration and Version Control

How the team worked together on KopraGrade, how Git is used, and a contribution log. The log states
plainly what the repository history shows: the commits in this repository are made by one Git
identity, because the other members' GitHub accounts were not available to this workspace.

## 1. Repository layout

```
kopragrade00/
  backend/            FastAPI app, tests, model files
  frontend/           Flutter app, tests, Android/iOS/web targets
  database/           schema.sql, seed.sql, advanced.sql, roles.sql, queries.sql
  docs/               ERD, data dictionary, normalization, transactions, ... (this folder)
  training/           training scripts and dataset (dataset not committed)
  render.yaml         Render deployment blueprint
  start_backend.bat   local start helpers
  build_apk.bat/.sh   APK build helpers
```

## 2. Branching model

The project uses a small, simple flow suited to a capstone team:

| Branch | Purpose |
|---|---|
| `main` | Always deployable. Render deploys from `main`. |
| `feature/<topic>` | One focused change (e.g. `feature/database-roles`). Opened as a PR, reviewed, then merged. |

For this final rubric-completion pass the work was done on a feature branch and merged back into
`main` with a merge commit, so the history shows the change as a unit rather than as loose edits.

### Commit message convention

```
<area>: <short imperative summary>

Optional body explaining why, and what was verified.
```

Examples from the real history:

```
Add web account menu and dashboard totals, and history search filters
Run inference on ONNX and keep photos in PostgreSQL
Serve the compiled Flutter web app from the API
```

## 3. What each member owns

Fill in the real names before submitting. The areas reflect the modules in the repository.

| Area | Files | Owner |
|---|---|---|
| Backend API and auth | `backend/app/routers/`, `backend/app/security.py` | _team member_ |
| ML pipeline (detector + quality model) | `backend/app/services/copra_detection.py`, `backend/app/services/classifier.py`, `training/` | _team member_ |
| Database design and advanced SQL | `database/`, `backend/app/db_setup.py` | _team member_ |
| Flutter UI and navigation | `frontend/lib/screens/`, `frontend/lib/widgets/` | _team member_ |
| Frontend state and API client | `frontend/lib/providers/`, `frontend/lib/core/` | _team member_ |
| Testing and deployment | `backend/tests/`, `frontend/test/`, `render.yaml`, `docs/testing.md` | _team member_ |
| Documentation | `docs/`, `README.md` | _team member_ |

## 4. Communication and review

- **Daily stand-up (async):** what was finished, what is next, what is blocked. The blocker list
  usually named missing credentials (email provider, Firebase) or a host limitation (Render SMTP
  ports, ephemeral disk).
- **Pairing:** difficult changes (ONNX inference, the privacy checks, the password-reset flow) were
  done in pairs or reviewed line by line before merging.
- **Code review checklist:**
  - the backend tests still pass against a **separate `_test` database**;
  - `flutter analyze` and `flutter test` are clean;
  - no secret is committed (`.env`, API keys, passwords);
  - a schema change updates `schema.sql`, `docs/erd.md` and the data dictionary together;
  - user-facing changes keep the farmer/buyer privacy rules intact.
- **Definition of done:** code + tests + documentation + a manual check on a real device/browser
  where the feature needs one.

## 5. Tools

| Purpose | Tool |
|---|---|
| Source control and review | Git, GitHub |
| Backend | Python 3.12, FastAPI, SQLAlchemy, asyncpg, pytest |
| Database | PostgreSQL 18, pgAdmin, `pg_dump` / `pg_restore` |
| ML | TensorFlow/Keras, ONNX Runtime, OpenCV, Pillow |
| Frontend | Flutter 3.47 / Dart 3.13, Riverpod, Dio |
| Deployment | Render (backend + web build), APK built locally |
| Docs | Markdown, Mermaid, a Pillow ERD generator (`docs/generate_erd.py`) |

## 6. Contribution log (repository evidence)

The repository contains **19 commits** from 2026-10-14 to 2026-12-02. The Git author recorded on
all of them is:

```
Daryl-Fryss <darylfryss.pusa@csucc.edu.ph>
```

This is the shared working account used on the machine where the project was assembled. It does
**not** mean that one person wrote every line; it means the other members' commits were not pushed
with their own GitHub identities. The project does not invent commits or authors that did not
happen.

Representative milestones from the real history:

| Date | Milestone |
|---|---|
| 2026-10-14 | Initial project files |
| 2026-10-21 | Semi-final UI design |
| 2026-11-26 | Adjustments |
| 2026-11-29 | ONNX inference; photos kept in PostgreSQL |
| 2026-11-29 | Flutter web build served by the API |
| 2026-11-30 | Password change and password reset flows |
| 2026-12-01 | Login/registration/home redesign; history search; dashboard totals |
| 2026-12-02 | Rubric completion: DB roles, advanced SQL, email delivery, notifications, documentation |

### How to make the contribution history stronger before submission

If the panel requires per-member commits, each member can do this with their own GitHub account
(no rewriting of existing history needed):

1. Create a branch: `git checkout -b feature/<your-area>`.
2. Make a small, real change in your area (a doc fix, a test, a UI tweak).
3. Commit with your own `user.name` / `user.email` and push.
4. Open a pull request, request review, and merge.

Suggested, genuinely useful tasks that spread across members:

- Add one more backend test for an edge case in your module.
- Improve one screen's accessibility (labels, contrast) and add a widget test.
- Add a data-dictionary row or a query example in `database/queries.sql`.
- Review and correct a section of `docs/`.

## 7. Uncommitted / external items and why

| Item | Why it is not in the repository |
|---|---|
| `backend/.env` | Contains the database password and `JWT_SECRET`. `.gitignore` excludes it; `.env.example` documents the keys. |
| `backups/*.dump` | Contains real user data and password hashes. Kept out of Git. |
| `training/dataset/` | Large image dataset; not suitable for Git. |
| Model files (`*.keras`, `*.onnx`, detector JSON) | Large binaries; provided separately and restored on the server. |
| Email provider key, Firebase credentials | Not available in this workspace. Documented as the remaining owner inputs. |

## 8. Handover notes

- The live backend is `https://kopragrade-api.onrender.com`.
- Render deploys from `main`; `render.yaml` lists the required environment variables.
- To finish real password-reset delivery, add `BREVO_API_KEY` (or `RESEND_API_KEY`) and a verified
  `EMAIL_FROM` in Render, then redeploy (`docs/email_delivery.md`).
- To switch to the least-privilege database role, follow `docs/database_security.md` **after a
  backup** and with the owner's approval.
- Rebuild the APK with `build_apk.bat`; the signing key is still the debug key, which is fine for a
  capstone demo but not for the Play Store.
- Keep the `_test` database separate. `pytest` refuses to run against a database whose name does not
  end in `_test`.
