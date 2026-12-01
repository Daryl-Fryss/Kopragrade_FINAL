"""Sends the password-reset email.

Production uses an HTTPS email API because Render's free web services cannot
connect to SMTP ports 25, 465 or 587. Set EMAIL_PROVIDER=brevo or resend and
EMAIL_API_KEY to enable it. SMTP remains available for local development or a
paid host, and LOG_RESET_CODES keeps the local/demo fallback working.

The reset code is always stored in the database; a delivery failure never
changes the public "if an account exists" response.
"""
import json
import logging
import smtplib
import ssl
import urllib.error
import urllib.request
from email.message import EmailMessage

from ..config import settings

logger = logging.getLogger("kopragrade")

_RESET_SUBJECT = "KopraGrade password reset code"


def _body(code: str) -> str:
    return (
        "Hello,\n\n"
        "Use this code to reset your KopraGrade password:\n\n"
        f"    {code}\n\n"
        f"It expires in {settings.password_reset_minutes} minutes and can be used once.\n"
        "If you did not ask for this, you can ignore this email; your password stays the same.\n\n"
        "KopraGrade\n"
    )


def _post_json(url: str, headers: dict[str, str], payload: dict) -> bool:
    data = json.dumps(payload).encode("utf-8")
    request = urllib.request.Request(url, data=data, headers=headers, method="POST")
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            status = getattr(response, "status", 200)
            if 200 <= status < 300:
                return True
            logger.error("Password reset email API returned HTTP %s", status)
            return False
    except urllib.error.HTTPError as exc:
        detail = ""
        try:
            detail = exc.read().decode("utf-8", "replace")[:500]
        except Exception:
            pass
        logger.error(
            "Password reset email API failed: HTTP %s %s", exc.code, detail
        )
        return False
    except Exception:
        logger.exception("Could not send the password reset email via the HTTPS API")
        return False


def _send_via_brevo(email: str, code: str) -> bool:
    if not (settings.email_api_key and settings.email_from):
        logger.error("EMAIL_PROVIDER=brevo needs EMAIL_API_KEY and EMAIL_FROM.")
        return False
    payload = {
        "sender": {
            "name": settings.email_from_name,
            "email": settings.email_from,
        },
        "to": [{"email": email}],
        "subject": _RESET_SUBJECT,
        "textContent": _body(code),
    }
    ok = _post_json(
        "https://api.brevo.com/v3/smtp/email",
        {
            "api-key": settings.email_api_key,
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
        payload,
    )
    if ok:
        logger.info("Password reset email sent to %s via Brevo", email)
    return ok


def _send_via_resend(email: str, code: str) -> bool:
    if not (settings.email_api_key and settings.email_from):
        logger.error("EMAIL_PROVIDER=resend needs EMAIL_API_KEY and EMAIL_FROM.")
        return False
    payload = {
        "from": f"{settings.email_from_name} <{settings.email_from}>",
        "to": [email],
        "subject": _RESET_SUBJECT,
        "text": _body(code),
    }
    ok = _post_json(
        "https://api.resend.com/emails",
        {
            "Authorization": f"Bearer {settings.email_api_key}",
            "Content-Type": "application/json",
        },
        payload,
    )
    if ok:
        logger.info("Password reset email sent to %s via Resend", email)
    return ok


def _send_via_smtp(email: str, code: str) -> bool:
    message = EmailMessage()
    message["Subject"] = _RESET_SUBJECT
    message["From"] = (
        settings.smtp_from or settings.smtp_user or "no-reply@kopragrade.local"
    )
    message["To"] = email
    message.set_content(_body(code))

    try:
        with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=20) as server:
            if settings.smtp_starttls:
                server.starttls(context=ssl.create_default_context())
            if settings.smtp_user:
                server.login(settings.smtp_user, settings.smtp_password or "")
            server.send_message(message)
        logger.info("Password reset email sent to %s via SMTP", email)
        return True
    except Exception:
        logger.exception("Could not send the password reset email via SMTP")
        return False


def send_password_reset(email: str, code: str) -> bool:
    provider = (settings.email_provider or "").strip().lower()
    if provider == "brevo":
        return _send_via_brevo(email, code)
    if provider == "resend":
        return _send_via_resend(email, code)
    if provider:
        logger.error(
            "Unsupported EMAIL_PROVIDER %r. Use brevo or resend.", settings.email_provider
        )
        return False

    if settings.smtp_host:
        return _send_via_smtp(email, code)

    if settings.log_reset_codes:
        logger.warning(
            "No email provider is configured. Password reset code for %s: %s "
            "(valid for %s minutes)",
            email,
            code,
            settings.password_reset_minutes,
        )
    else:
        logger.warning(
            "No email provider is configured; the password reset email was not sent."
        )
    return False
