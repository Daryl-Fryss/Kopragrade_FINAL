"""Sends the password-reset email.

If SMTP is not configured, the code is written to the server log when LOG_RESET_CODES
is true. That keeps the feature usable in local development and in the capstone demo;
in production, configure SMTP and set LOG_RESET_CODES=false.
"""
import logging
import smtplib
import ssl
from email.message import EmailMessage

from ..config import settings

logger = logging.getLogger("kopragrade")


def send_password_reset(email: str, code: str) -> bool:
    if not settings.smtp_host:
        if settings.log_reset_codes:
            logger.warning(
                "SMTP is not configured. Password reset code for %s: %s (valid for %s minutes)",
                email, code, settings.password_reset_minutes,
            )
        return False

    message = EmailMessage()
    message["Subject"] = "KopraGrade password reset code"
    message["From"] = settings.smtp_from or settings.smtp_user or "no-reply@kopragrade.local"
    message["To"] = email
    message.set_content(
        "Hello,\n\n"
        "Use this code to reset your KopraGrade password:\n\n"
        f"    {code}\n\n"
        f"It expires in {settings.password_reset_minutes} minutes and can be used once.\n"
        "If you did not ask for this, you can ignore this email; your password stays the same.\n\n"
        "KopraGrade\n"
    )

    try:
        with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=20) as server:
            if settings.smtp_starttls:
                server.starttls(context=ssl.create_default_context())
            if settings.smtp_user:
                server.login(settings.smtp_user, settings.smtp_password or "")
            server.send_message(message)
        logger.info("Password reset email sent to %s", email)
        return True
    except Exception:  # noqa: BLE001 - email failure must not reveal anything to the caller
        logger.exception("Could not send the password reset email")
        return False
