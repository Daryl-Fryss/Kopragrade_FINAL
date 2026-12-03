"""Password-reset delivery through an HTTPS email API (Brevo / Resend) and the log fallback."""
import json
from dataclasses import replace


class _FakeResponse:
    def __init__(self) -> None:
        self.status = 200

    def read(self) -> bytes:
        return b'{"ok":true}'

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False


def _settings(**overrides):
    # Imported inside the helper on purpose: app.config must load only after the
    # test session has pointed DATABASE_URL at the throwaway test database.
    from app.config import settings

    base = dict(
        email_provider="auto",
        brevo_api_key=None,
        resend_api_key=None,
        smtp_host=None,
        email_from="no-reply@example.com",
        email_from_name="KopraGrade",
    )
    base.update(overrides)
    return replace(settings, **base)


def _capture(monkeypatch):
    from app.services import mailer

    calls = []

    def fake_urlopen(request, timeout=None):
        calls.append(
            {
                "url": request.full_url,
                "headers": {k.lower(): v for k, v in request.header_items()},
                "body": json.loads(request.data.decode("utf-8")),
                "timeout": timeout,
            }
        )
        return _FakeResponse()

    monkeypatch.setattr(mailer, "urlopen", fake_urlopen)
    return calls, mailer


def test_auto_prefers_brevo_https(monkeypatch):
    calls, mailer = _capture(monkeypatch)
    monkeypatch.setattr(mailer, "settings", _settings(brevo_api_key="brevo-key"))

    assert mailer.send_password_reset("farmer@example.com", "CODE-123") is True

    assert len(calls) == 1
    call = calls[0]
    assert call["url"] == "https://api.brevo.com/v3/smtp/email"
    assert call["headers"]["api-key"] == "brevo-key"
    assert call["body"]["to"] == [{"email": "farmer@example.com"}]
    assert call["body"]["sender"]["email"] == "no-reply@example.com"
    assert "CODE-123" in call["body"]["textContent"]


def test_resend_payload(monkeypatch):
    calls, mailer = _capture(monkeypatch)
    monkeypatch.setattr(
        mailer,
        "settings",
        _settings(email_provider="resend", resend_api_key="resend-key"),
    )

    assert mailer.send_password_reset("buyer@example.com", "CODE-456") is True

    assert calls[0]["url"] == "https://api.resend.com/emails"
    assert calls[0]["headers"]["authorization"] == "Bearer resend-key"
    # Cloudflare in front of api.resend.com rejects the default Python-urllib agent.
    assert calls[0]["headers"]["user-agent"].startswith("KopraGrade/")
    assert calls[0]["body"]["to"] == ["buyer@example.com"]
    assert calls[0]["body"]["from"] == "KopraGrade <no-reply@example.com>"
    assert "CODE-456" in calls[0]["body"]["text"]


def test_log_fallback_returns_false(monkeypatch, caplog):
    from app.services import mailer

    monkeypatch.setattr(mailer, "settings", _settings(log_reset_codes=True))

    with caplog.at_level("WARNING"):
        assert mailer.send_password_reset("nobody@example.com", "CODE-789") is False

    assert "CODE-789" in caplog.text


def test_brevo_without_a_key_is_not_configured():
    assert _settings(brevo_api_key=None).password_reset_email_configured is False
    assert _settings(brevo_api_key="key").password_reset_email_configured is True
    assert _settings(email_provider="brevo", brevo_api_key=None).effective_email_provider == "brevo"
