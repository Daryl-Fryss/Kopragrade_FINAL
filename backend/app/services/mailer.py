"""Sends the password-reset email.

Delivery is chosen automatically from the configured settings:

* ``BREVO_API_KEY``   -> Brevo transactional email over HTTPS (port 443)
* ``RESEND_API_KEY``  -> Resend transactional email over HTTPS (port 443)
* ``SMTP_HOST``       -> classic SMTP (STARTTLS on port 587 by default)
* nothing configured  -> the code is written to the server log when
  ``LOG_RESET_CODES`` is true (local development only)

``EMAIL_PROVIDER`` can force one path (``brevo``, ``resend``, ``smtp`` or ``log``).
HTTPS is the recommended production option because many free hosts, including
Render's free plan, block outbound SMTP ports 25/465/587 while allowing 443.

``EMAIL_FROM`` must be a sender address the provider has verified. The email
body never contains anything except the one-time reset code and its expiry.
"""
import json
import logging
import smtplib
import ssl
from email.message import EmailMessage
from urllib.error import HTTPError
from urllib.request import Request, urlopen

from ..config import Settings, settings

logger = logging.getLogger("kopragrade")

_BREVO_URL = "https://api.brevo.com/v3/smtp/email"
_RESEND_URL = "https://api.resend.com/emails"
_SUBJECT = "KopraGrade password reset code"


def _body(code: str, minutes: int) -> str:
    return (
        "Hello,\n\n"
        "Use this code to reset your KopraGrade password:\n\n"
        f"    {code}\n\n"
        f"It expires in {minutes} minutes and can be used once.\n"
        "If you did not ask for this, you can ignore this email; your password stays the same.\n\n"
        "KopraGrade\n"
    )


def _post_json(url: str, payload: dict, headers: dict) -> None:
    """POST JSON and raise a readable error when the provider refuses it."""
    request = Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Content-Type": "application/json",
            "Accept": "application/json",
            # Resend sits behind Cloudflare, which refuses the default Python-urllib
            # user agent with "Error 1010: browser_signature_banned". Any identifiably
            # non-browser agent is allowed, so identify the app honestly.
            "User-Agent": "KopraGrade/1.0 (+https://kopragrade-api.onrender.com)",
            **headers,
        },
        method="POST",
    )
    try:
        with urlopen(request, timeout=20) as response:
            response.read()
    except HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace")[:500]
        raise RuntimeError(f"email provider returned HTTP {exc.code}: {detail}") from exc


def _send_brevo(email: str, code: str, config: Settings) -> bool:
    if not config.brevo_api_key or not config.email_from:
        logger.error("Brevo is selected but BREVO_API_KEY or EMAIL_FROM is missing")
        return False
    text = _body(code, config.password_reset_minutes)
    payload = {
        "sender": {"email": config.email_from, "name": config.email_from_name},
        "to": [{"email": email}],
        "subject": _SUBJECT,
        "textContent": text,
    }
    _post_json(_BREVO_URL, payload, {"api-key": config.brevo_api_key})
    return True


def _send_resend(email: str, code: str, config: Settings) -> bool:
    if not config.resend_api_key or not config.email_from:
        logger.error("Resend is selected but RESEND_API_KEY or EMAIL_FROM is missing")
        return False
    payload = {
        "from": f"{config.email_from_name} <{config.email_from}>",
        "to": [email],
        "subject": _SUBJECT,
        "text": _body(code, config.password_reset_minutes),
    }
    _post_json(_RESEND_URL, payload, {"Authorization": f"Bearer {config.resend_api_key}"})
    return True


def _send_smtp(email: str, code: str, config: Settings) -> bool:
    message = EmailMessage()
    message["Subject"] = _SUBJECT
    message["From"] = config.smtp_from or config.smtp_user or "no-reply@kopragrade.local"
    message["To"] = email
    message.set_content(_body(code, config.password_reset_minutes))

    with smtplib.SMTP(config.smtp_host, config.smtp_port, timeout=20) as server:
        if config.smtp_starttls:
            server.starttls(context=ssl.create_default_context())
        if config.smtp_user:
            server.login(config.smtp_user, config.smtp_password or "")
        server.send_message(message)
    return True


def send_password_reset(email: str, code: str) -> bool:
    """Returns True only when a delivery channel accepted the message."""
    provider = settings.effective_email_provider

    if provider == "log":
        if settings.log_reset_codes:
            logger.warning(
                "No email provider is configured. Password reset code for %s: %s "
                "(valid for %s minutes)",
                email,
                code,
                settings.password_reset_minutes,
            )
        else:
            logger.error(
                "No email provider is configured and LOG_RESET_CODES is false; "
                "the reset email for %s was not sent",
                email,
            )
        return False

    try:
        if provider == "brevo":
            sent = _send_brevo(email, code, settings)
        elif provider == "resend":
            sent = _send_resend(email, code, settings)
        elif provider == "smtp":
            sent = _send_smtp(email, code, settings)
        else:  # pragma: no cover - guarded by Settings validation
            logger.error("Unknown EMAIL_PROVIDER %r", provider)
            return False
    except Exception:  # noqa: BLE001 - email failure must not reveal anything to the caller
        logger.exception("Could not send the password reset email via %s", provider)
        return False

    if sent:
        logger.info("Password reset email sent to %s via %s", email, provider)
    return sent
