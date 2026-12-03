# Password-Reset Email Delivery

The forgot-password flow is implemented end to end **in code**: request → one-time code → email →
reset → old sessions invalidated. The only remaining production requirement is an email-provider
API key and a verified sender address.

> **Current state:** no Brevo/Resend API key is present in the workspace or the Render
> environment. The code therefore falls back to the server log in development. The local Gmail
> SMTP password is not a valid 16-character app password, and Render's free plan blocks outbound
> SMTP ports 25/465/587. Use an HTTPS provider (port 443) to finish the last step.

## 1. How the flow works

```
Flutter "Forgot password?"
        |
        v
POST /api/auth/forgot-password  { "email": "..." }
        |
        +--> always returns a generic 200 (does not reveal whether the email exists)
        |
        +--> creates a random one-time code
        +--> stores only SHA-256(code) and an expiry in users
        +--> sends the code through the configured channel
                    |
                    +-- Brevo HTTPS API   (recommended)
                    +-- Resend HTTPS API
                    +-- SMTP              (local/paid hosts that allow it)
                    +-- server log        (development only)
        |
        v
User enters the code
POST /api/auth/reset-password  { "token": "...", "new_password": "..." }
        |
        +--> checks hash + expiry
        +--> stores a new bcrypt password
        +--> increments token_version (all old JWTs stop working)
        +--> clears the reset token
```

Relevant code:

| File | Responsibility |
|---|---|
| `backend/app/routers/auth.py` | Endpoints, throttle, token creation and reset |
| `backend/app/services/mailer.py` | Brevo/Resend/SMTP/log delivery |
| `backend/app/config.py` | Provider selection and `password_reset_email_configured` |
| `backend/app/main.py` | `/api/health` reports the provider and whether it is configured |
| `backend/tests/test_mailer.py` | Payload/header tests for both HTTPS providers |
| `backend/tests/test_password_flows.py` | Full forgot/reset/expiry/one-time-use tests |

## 2. Provider selection

`EMAIL_PROVIDER` can be `auto`, `brevo`, `resend`, `smtp` or `log`. With `auto` (the default),
the first configured channel wins in this order:

1. `BREVO_API_KEY`
2. `RESEND_API_KEY`
3. `SMTP_HOST`
4. log fallback

`EMAIL_FROM` must be a sender the provider has verified. `EMAIL_FROM_NAME` is the display name
(default `KopraGrade`).

## 3. Option A — Brevo (recommended)

1. Create a free Brevo account at <https://www.brevo.com/>.
2. Verify the sender address under **Settings → Senders & IP → Senders**. Use an address you can
   receive mail at (for example your Gmail address). Brevo sends a verification link.
3. Create an API key under **Settings → SMTP & API → API Keys**. Copy it once.
4. Set these environment variables in Render (or `backend/.env` locally):

   ```
   EMAIL_PROVIDER=auto
   BREVO_API_KEY=xkeysib-...
   EMAIL_FROM=your-verified-sender@example.com
   EMAIL_FROM_NAME=KopraGrade
   LOG_RESET_CODES=false
   ```

5. Redeploy/restart and check:

   ```
   GET https://kopragrade-api.onrender.com/api/health
   ```

   Expected:

   ```json
   "password_reset_email": { "provider": "brevo", "configured": true }
   ```

6. In the app, use **Forgot password?** with a real account email. The message should arrive from
   the verified sender within a minute. Enter the code and set a new password. Confirm that the old
   password no longer works and the new one does.

Brevo's free plan currently allows a limited number of emails per day, which is enough for a
capstone demo. Check the Brevo dashboard's **Transactional → Logs** if a message is not delivered.

## 4. Option B — Resend

1. Create an account at <https://resend.com/> and an API key under **API Keys**.
2. Verify a domain, or while testing use `onboarding@resend.dev` as `EMAIL_FROM`. The test sender
   can only deliver to the account owner's own address.
3. Set:

   ```
   EMAIL_PROVIDER=auto
   RESEND_API_KEY=re_...
   EMAIL_FROM=onboarding@resend.dev
   EMAIL_FROM_NAME=KopraGrade
   LOG_RESET_CODES=false
   ```

4. Verify `/api/health` shows `"provider": "resend"` and `"configured": true`.

## 5. Option C — SMTP (local or a host that allows it)

```
EMAIL_PROVIDER=smtp
SMTP_HOST=smtp.example.com
SMTP_PORT=587
SMTP_USER=...
SMTP_PASSWORD=...
SMTP_FROM=no-reply@example.com
SMTP_STARTTLS=true
LOG_RESET_CODES=false
```

For Gmail, `SMTP_PASSWORD` must be a 16-character **App Password** created with 2-Step Verification
enabled, not the normal Google password. Gmail also requires the sender to match the account. This
path works locally but **not on Render's free plan**, which blocks outbound SMTP ports. That is why
the HTTPS options are recommended.

### This project's setup

- **Local development** (`backend/.env`) uses `EMAIL_PROVIDER=smtp` with a Gmail App Password, so
  `localhost` can send reset codes to any Gmail address. `LOG_RESET_CODES=false` keeps the code out
  of the log even locally.
- **Production** (Render) uses `EMAIL_PROVIDER=auto` + `RESEND_API_KEY`, because free instances block
  SMTP ports. The Resend test sender only reaches the account owner until a domain is verified.
- The web app may be served on a different local port (for example `http://localhost:64010`); it
  points at `http://localhost:8000` automatically. The API allows the
  `ngrok-skip-browser-warning` header so the app's CORS preflight passes on both addresses.

## 6. Development fallback

With no provider configured and `LOG_RESET_CODES=true`, the API writes the code to its log:

```
WARNING  No email provider is configured. Password reset code for user@example.com: ABC123
```

This makes the flow demonstrable without an email account, but it is **not** end-to-end delivery
and must never be used in production. `render.yaml` sets `LOG_RESET_CODES=false`.

## 7. Tests

The mailer tests do not need a real key; they replace the HTTP call and inspect the request:

```
cd backend
.venv\Scripts\activate
set TEST_DATABASE_URL=postgresql+asyncpg://postgres:PASSWORD@localhost:5432/kopragrade_test
pytest tests/test_mailer.py tests/test_password_flows.py -q
```

What they cover:

- `auto` chooses Brevo when `BREVO_API_KEY` is set;
- the Brevo request goes to `https://api.brevo.com/v3/smtp/email` with the `api-key` header and the
  code in `textContent`;
- the Resend request goes to `https://api.resend.com/emails` with a Bearer token and the code in
  `text`;
- the log fallback returns `False` and logs the code when no provider exists;
- `password_reset_email_configured` is false without a key/sender;
- forgot-password always returns a generic success;
- a wrong, expired or already-used code is rejected;
- a successful reset changes the password and invalidates old tokens.

Full suite: **74 passed** (see `docs/testing.md`).

## 8. Troubleshooting

| Symptom | Check |
|---|---|
| `/api/health` shows `"provider": "log"` | No key and no SMTP host reached the API. Set the Render environment variable and redeploy. |
| `"configured": false` with provider `brevo` | `BREVO_API_KEY` or `EMAIL_FROM` is empty. |
| Provider returns HTTP 401/403 | Wrong/revoked API key. If the body mentions Cloudflare `Error 1010` / `browser_signature_banned`, the request user agent was blocked; the API identifies itself with `User-Agent: KopraGrade/1.0`, so redeploy if this appears. |
| Provider returns HTTP 400 "sender not verified" | Verify `EMAIL_FROM` in the provider dashboard, or use the provider's test sender. |
| Email is in spam | Use a verified domain/sender, add SPF/DKIM records in the provider, and avoid all-caps subjects. |
| Code expires too fast | Increase `PASSWORD_RESET_MINUTES` (default 30). |
| Old login still works after reset | `token_version` must increment; the API does this automatically. Clear the app's saved token or log in again. |
| `Connection unexpectedly closed` on SMTP | The host blocks the port, or Gmail rejected a non-app password. Use Brevo/Resend. |

## 9. Security notes

- The API response never contains the reset code.
- Only the SHA-256 hash of the code is stored; a database reader cannot recover the code.
- Codes are single-use and expire.
- A successful reset increments `token_version`, invalidating every JWT issued before it.
- The same generic response is returned whether or not the email exists, so the endpoint cannot
  be used to enumerate accounts.
- The in-process throttle allows one email per address per minute. A multi-worker deployment should
  move this to Redis or a database table.
- `LOG_RESET_CODES` must be `false` in production.

## 10. What is still required from the owner

Only two values are missing:

1. `BREVO_API_KEY` (or `RESEND_API_KEY`)
2. A verified `EMAIL_FROM`

Add them in **Render → kopragrade-api → Environment**, redeploy, and confirm `/api/health` shows
`"configured": true`. No code change is needed.
