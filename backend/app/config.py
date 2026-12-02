"""Reads the settings from backend/.env (python-dotenv) and from the environment."""
import os
from dataclasses import dataclass
from pathlib import Path
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from dotenv import load_dotenv

from .dburl import normalize_database_url
from .paths import BACKEND_DIR, PROJECT_DIR  # noqa: F401  (PROJECT_DIR is re-exported)

# Values already set in the real environment win over the .env file.
load_dotenv(BACKEND_DIR / ".env")


def _required(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        raise RuntimeError(f"Missing required setting {name}. Copy .env.example to .env and fill it in.")
    return value


def _number(name: str, default: str, kind=float):
    raw = os.environ.get(name, default).strip() or default
    try:
        return kind(raw)
    except ValueError:
        raise RuntimeError(f"Setting {name} must be a number, but it is: {raw!r}") from None


def _path(name: str, default: str) -> Path:
    raw = os.environ.get(name, "").strip() or default
    path = Path(raw)
    return (path if path.is_absolute() else BACKEND_DIR / path).resolve()


def _boolean(name: str, default: str) -> bool:
    raw = os.environ.get(name, default).strip().lower() or default
    if raw in ("1", "true", "yes", "on"):
        return True
    if raw in ("0", "false", "no", "off"):
        return False
    raise RuntimeError(f"Setting {name} must be true or false, but it is: {raw!r}")


@dataclass(frozen=True)
class Settings:
    database_url: str
    jwt_secret: str
    jwt_expire_minutes: int
    images_dir: Path
    max_upload_bytes: int
    low_confidence_threshold: float
    reject_below_confidence: float
    cors_origins: list[str]
    app_timezone: str
    model_path: Path
    class_names_path: Path
    copra_detector_path: Path
    copra_detection_required: bool
    copra_detect_threshold: float | None
    smtp_host: str | None
    smtp_port: int
    smtp_user: str | None
    smtp_password: str | None
    smtp_from: str | None
    smtp_starttls: bool
    password_reset_minutes: int
    log_reset_codes: bool
    email_provider: str
    brevo_api_key: str | None
    resend_api_key: str | None
    email_from: str | None
    email_from_name: str

    @property
    def effective_email_provider(self) -> str:
        """Which delivery path is actually used, after resolving "auto"."""
        if self.email_provider != "auto":
            return self.email_provider
        if self.brevo_api_key:
            return "brevo"
        if self.resend_api_key:
            return "resend"
        if self.smtp_host:
            return "smtp"
        return "log"

    @property
    def password_reset_email_configured(self) -> bool:
        provider = self.effective_email_provider
        if provider in ("brevo", "resend"):
            return bool((self.brevo_api_key if provider == "brevo" else self.resend_api_key) and self.email_from)
        if provider == "smtp":
            return bool(self.smtp_host and (self.smtp_from or self.smtp_user))
        return False


def load_settings() -> Settings:
    jwt_secret = _required("JWT_SECRET")
    if len(jwt_secret) < 32 or jwt_secret.startswith("PASTE_"):
        raise RuntimeError(
            "JWT_SECRET is too short or still the example value. Create a real one with:\n"
            '  python -c "import secrets; print(secrets.token_hex(32))"'
        )

    timezone_name = os.environ.get("APP_TIMEZONE", "Asia/Manila").strip() or "Asia/Manila"
    try:
        ZoneInfo(timezone_name)
    except (ZoneInfoNotFoundError, ValueError):
        raise RuntimeError(f"APP_TIMEZONE {timezone_name!r} is not a valid time zone name.") from None

    origins_raw = os.environ.get("CORS_ORIGINS", "*").strip() or "*"
    origins = ["*"] if origins_raw == "*" else [o.strip() for o in origins_raw.split(",") if o.strip()]

    email_provider = (os.environ.get("EMAIL_PROVIDER", "auto").strip() or "auto").lower()
    if email_provider not in {"auto", "brevo", "resend", "smtp", "log"}:
        raise RuntimeError(
            "EMAIL_PROVIDER must be auto, brevo, resend, smtp or log. "
            f"Got: {email_provider!r}"
        )

    settings = Settings(
        database_url=normalize_database_url(_required("DATABASE_URL")),
        jwt_secret=jwt_secret,
        jwt_expire_minutes=_number("JWT_EXPIRE_MINUTES", "1440", int),
        images_dir=_path("IMAGES_DIR", "../uploaded_images"),
        max_upload_bytes=int(_number("MAX_UPLOAD_MB", "5", float) * 1024 * 1024),
        low_confidence_threshold=_number("LOW_CONFIDENCE_THRESHOLD", "70", float),
        reject_below_confidence=_number("REJECT_BELOW_CONFIDENCE", "50", float),
        cors_origins=origins,
        app_timezone=timezone_name,
        model_path=_path("MODEL_PATH", "model/kopragrade_model.keras"),
        class_names_path=_path("CLASS_NAMES_PATH", "model/class_names.json"),
        copra_detector_path=_path("COPRA_DETECTOR_PATH", "model/copra_detector.json"),
        copra_detection_required=_boolean("COPRA_DETECTION_REQUIRED", "true"),
        copra_detect_threshold=(
            _number("COPRA_DETECT_THRESHOLD", "0", float) or None
        ),
        smtp_host=(os.environ.get("SMTP_HOST", "").strip() or None),
        smtp_port=_number("SMTP_PORT", "587", int),
        smtp_user=(os.environ.get("SMTP_USER", "").strip() or None),
        smtp_password=(os.environ.get("SMTP_PASSWORD", "").strip() or None),
        smtp_from=(os.environ.get("SMTP_FROM", "").strip() or None),
        smtp_starttls=_boolean("SMTP_STARTTLS", "true"),
        password_reset_minutes=_number("PASSWORD_RESET_MINUTES", "30", int),
        log_reset_codes=_boolean("LOG_RESET_CODES", "true"),
        email_provider=email_provider,
        brevo_api_key=(os.environ.get("BREVO_API_KEY", "").strip() or None),
        resend_api_key=(os.environ.get("RESEND_API_KEY", "").strip() or None),
        email_from=(os.environ.get("EMAIL_FROM", "").strip() or None),
        email_from_name=(os.environ.get("EMAIL_FROM_NAME", "").strip() or "KopraGrade"),
    )
    if settings.copra_detect_threshold is not None and not (0.0 < settings.copra_detect_threshold < 1.0):
        raise RuntimeError("COPRA_DETECT_THRESHOLD must be between 0 and 1 (or empty to use the trained value).")
    settings.images_dir.mkdir(parents=True, exist_ok=True)
    return settings


settings = load_settings()
