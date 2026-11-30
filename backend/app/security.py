"""Password hashing (bcrypt), login tokens (JWT), and password-reset codes."""
import hashlib
import secrets
from datetime import datetime, timedelta, timezone

import bcrypt
import jwt

from .config import settings

BCRYPT_ROUNDS = 10
JWT_ALGORITHM = "HS256"


def hash_password(password: str) -> str:
    return bcrypt.hashpw(password.encode("utf-8"), bcrypt.gensalt(rounds=BCRYPT_ROUNDS)).decode("ascii")


def verify_password(password: str, password_hash: str) -> bool:
    try:
        return bcrypt.checkpw(password.encode("utf-8"), password_hash.encode("ascii"))
    except ValueError:
        return False


# Compared against when an email does not exist, so login takes about the same time either way.
DUMMY_HASH = hash_password("not-a-real-password")


def create_access_token(user_id: int, role: str, token_version: int = 0) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user_id),
        "role": role,
        "ver": int(token_version),
        "iat": now,
        "exp": now + timedelta(minutes=settings.jwt_expire_minutes),
    }
    return jwt.encode(payload, settings.jwt_secret, algorithm=JWT_ALGORITHM)


def decode_access_token(token: str) -> dict:
    """Raises jwt.PyJWTError if the token is invalid or expired."""
    return jwt.decode(
        token,
        settings.jwt_secret,
        algorithms=[JWT_ALGORITHM],
        options={"require": ["exp", "sub"]},
    )


def new_password_reset_token() -> tuple[str, str]:
    """Returns (code for the user, SHA-256 hash for the database).

    Only the hash is stored, so a database leak does not expose usable reset codes.
    """
    code = secrets.token_urlsafe(32)
    return code, hash_password_reset_token(code)


def hash_password_reset_token(code: str) -> str:
    return hashlib.sha256(code.strip().encode("utf-8")).hexdigest()
