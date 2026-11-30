"""POST /api/auth/register, /login, /forgot-password and /reset-password"""
import secrets
import time
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException
from fastapi.concurrency import run_in_threadpool
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from ..config import settings
from ..database import get_db
from ..models import User
from ..schemas import (
    ForgotPasswordIn,
    LoginIn,
    LoginResponse,
    MessageResponse,
    RegisterIn,
    ResetPasswordIn,
    UserOut,
    UserResponse,
)
from ..security import (
    DUMMY_HASH,
    create_access_token,
    hash_password,
    hash_password_reset_token,
    new_password_reset_token,
    verify_password,
)
from ..services.mailer import send_password_reset

router = APIRouter(prefix="/api/auth", tags=["auth"])

# Simple in-process throttle: one reset email per address per minute. It is enough for a
# single instance and prevents the endpoint from being used to spam an inbox.
_reset_requests: dict[str, float] = {}
_RESET_INTERVAL_SECONDS = 60


def _username_from_email(email: str, attempt: int) -> str:
    """The register form only asks for name/email/password/role, so a username is made from the email."""
    base = "".join(c for c in email.split("@")[0] if c.isalnum() or c in "_.-")[:40] or "user"
    if len(base) < 3:
        base += "000"
    return base if attempt == 0 else f"{base[:40]}{secrets.randbelow(9900) + 100}"


@router.post("/register", status_code=201, response_model=UserResponse)
async def register(body: RegisterIn, db: AsyncSession = Depends(get_db)):
    if await db.scalar(select(User.user_id).where(User.email == body.email)):
        raise HTTPException(409, "An account with this email already exists.")

    password_hash = await run_in_threadpool(hash_password, body.password)

    for attempt in range(5):
        user = User(
            username=body.username or _username_from_email(body.email, attempt),
            password=password_hash,
            name=body.name,
            email=body.email,
            role=body.role,
        )
        db.add(user)
        try:
            await db.commit()
            return {"user": UserOut.model_validate(user)}
        except IntegrityError:
            await db.rollback()
            # someone registered the same email at the very same moment?
            if await db.scalar(select(User.user_id).where(User.email == body.email)):
                raise HTTPException(409, "An account with this email already exists.") from None
            if body.username:
                raise HTTPException(409, "That username is already taken.") from None
            # a generated username collided: loop and try another one

    raise HTTPException(409, "Could not create a unique username. Please try again.")


@router.post("/login", response_model=LoginResponse)
async def login(body: LoginIn, db: AsyncSession = Depends(get_db)):
    email = body.email.strip().lower()
    if not email or not body.password:
        raise HTTPException(400, "Email and password are required.")

    user = await db.scalar(select(User).where(User.email == email))
    ok = await run_in_threadpool(verify_password, body.password, user.password if user else DUMMY_HASH)
    if user is None or not ok:
        raise HTTPException(401, "Invalid email or password.")

    return {"token": create_access_token(user.user_id, user.role, user.token_version or 0),
            "user": UserOut.model_validate(user)}


@router.post("/forgot-password", response_model=MessageResponse)
async def forgot_password(body: ForgotPasswordIn, db: AsyncSession = Depends(get_db)):
    """Starts a password reset. The answer is always the same, so it cannot be used to
    discover which emails have accounts."""
    generic = {"message": "If an account exists for that email, a reset code has been sent."}
    email = body.email.strip().lower()
    if not email or "@" not in email:
        return generic

    now = time.monotonic()
    last = _reset_requests.get(email)
    if last is not None and now - last < _RESET_INTERVAL_SECONDS:
        return generic
    _reset_requests[email] = now

    user = await db.scalar(select(User).where(User.email == email))
    if user is None:
        return generic

    code, digest = new_password_reset_token()
    user.reset_token_hash = digest
    user.reset_token_expires = (
        datetime.now(timezone.utc).replace(tzinfo=None)
        + timedelta(minutes=settings.password_reset_minutes)
    )
    await db.commit()

    await run_in_threadpool(send_password_reset, email, code)
    return generic


@router.post("/reset-password", response_model=MessageResponse)
async def reset_password(body: ResetPasswordIn, db: AsyncSession = Depends(get_db)):
    digest = hash_password_reset_token(body.token)
    user = await db.scalar(select(User).where(User.reset_token_hash == digest))
    now = datetime.now(timezone.utc).replace(tzinfo=None)

    if user is None or user.reset_token_expires is None or user.reset_token_expires < now:
        raise HTTPException(
            400, "This reset code is invalid or has expired. Please request a new one."
        )

    user.password = await run_in_threadpool(hash_password, body.new_password)
    user.reset_token_hash = None
    user.reset_token_expires = None
    user.token_version = int(user.token_version or 0) + 1  # sign out every existing session
    await db.commit()

    return {"message": "Your password has been updated. Please sign in."}
