"""GET /api/users/me, PUT /api/users/me, and POST /api/users/me/password"""
from fastapi import APIRouter, Depends, HTTPException
from fastapi.concurrency import run_in_threadpool
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..deps import CurrentUser, get_current_user
from ..models import User
from ..schemas import ChangePasswordIn, MessageResponse, ProfileIn, UserOut, UserResponse
from ..security import hash_password, verify_password

router = APIRouter(prefix="/api/users", tags=["users"])


@router.get("/me", response_model=UserResponse)
async def read_me(user: CurrentUser = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    row = await db.scalar(select(User).where(User.user_id == user.id))
    return {"user": UserOut.model_validate(row)}


@router.put("/me", response_model=UserResponse)
async def update_me(
    body: ProfileIn, user: CurrentUser = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    row = await db.scalar(select(User).where(User.user_id == user.id))
    row.name = body.name
    row.contact = body.contact
    await db.commit()
    return {"user": UserOut.model_validate(row)}


@router.post("/me/password", response_model=MessageResponse)
async def change_password(
    body: ChangePasswordIn,
    user: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Changes the password of the signed-in user.

    The current password is required, the new one must differ from it, and every existing
    session is invalidated by incrementing token_version.
    """
    row = await db.scalar(select(User).where(User.user_id == user.id))
    if row is None:
        raise HTTPException(401, "This account no longer exists.")

    ok = await run_in_threadpool(verify_password, body.current_password, row.password)
    if not ok:
        raise HTTPException(400, "Your current password is incorrect.")
    if body.current_password == body.new_password:
        raise HTTPException(400, "Choose a password that is different from your current one.")

    row.password = await run_in_threadpool(hash_password, body.new_password)
    row.reset_token_hash = None
    row.reset_token_expires = None
    row.token_version = int(row.token_version or 0) + 1
    await db.commit()

    return {"message": "Password updated. Please sign in again."}
