"""Buyer access requests and farmer permissions.

Rules enforced here and in services/access_control.py:
* a buyer has no access to any farmer's records until that farmer approves a request;
* only the farmer named on a request can approve, reject or revoke it;
* revoking takes effect immediately for history, grading details and photos.
"""
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import and_, func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import aliased

from ..database import get_db
from ..deps import CurrentUser, get_current_user, require_role
from ..models import AccessRequest, User
from ..schemas import (
    AccessDecisionIn,
    AccessListResponse,
    AccessPartyOut,
    AccessRequestIn,
    AccessRequestOut,
    AccessRequestResponse,
    AccessSummaryOut,
    FarmerDirectoryItem,
    FarmerDirectoryResponse,
)

router = APIRouter(prefix="/api/access", tags=["access"])


def _utc(value: datetime | None) -> datetime | None:
    """Timestamps are stored as naive UTC (the database connection uses UTC)."""
    return value.replace(tzinfo=timezone.utc) if value is not None else None


def _party(user: User, *, reveal_contact: bool) -> AccessPartyOut:
    return AccessPartyOut(
        user_id=user.user_id,
        name=user.name,
        email=user.email if reveal_contact else None,
        contact=user.contact if reveal_contact else None,
    )


def _out(request: AccessRequest, farmer: User, buyer: User, *, reveal_buyer_contact: bool) -> AccessRequestOut:
    return AccessRequestOut(
        request_id=request.request_id,
        status=request.status,
        message=request.message,
        requested_at=_utc(request.requested_at),
        responded_at=_utc(request.responded_at),
        farmer=_party(farmer, reveal_contact=False),
        buyer=_party(buyer, reveal_contact=reveal_buyer_contact),
    )


async def _people(db: AsyncSession, request: AccessRequest) -> tuple[User, User]:
    farmer = aliased(User)
    buyer = aliased(User)
    row = (
        await db.execute(
            select(farmer, buyer)
            .select_from(AccessRequest)
            .join(farmer, farmer.user_id == AccessRequest.farmer_id)
            .join(buyer, buyer.user_id == AccessRequest.buyer_id)
            .where(AccessRequest.request_id == request.request_id)
        )
    ).first()
    if row is None:  # the account was deleted in the meantime
        raise HTTPException(404, "Access request not found.")
    return row[0], row[1]


async def _list(db: AsyncSession, where, *, reveal_buyer_contact: bool) -> list[AccessRequestOut]:
    farmer = aliased(User)
    buyer = aliased(User)
    rows = (
        await db.execute(
            select(AccessRequest, farmer, buyer)
            .join(farmer, farmer.user_id == AccessRequest.farmer_id)
            .join(buyer, buyer.user_id == AccessRequest.buyer_id)
            .where(where)
            .order_by(
                # pending first, then newest activity
                AccessRequest.status != "pending",
                func.coalesce(AccessRequest.responded_at, AccessRequest.requested_at).desc(),
            )
        )
    ).all()
    return [_out(r[0], r[1], r[2], reveal_buyer_contact=reveal_buyer_contact) for r in rows]


# --------------------------------------------------------------- buyer side

@router.get("/farmers", response_model=FarmerDirectoryResponse)
async def farmer_directory(
    q: str | None = Query(None, max_length=100),
    user: CurrentUser = Depends(require_role("buyer")),
    db: AsyncSession = Depends(get_db),
):
    """Public farmer directory for sending access requests. Never includes copra records."""
    conditions = [User.role == "farmer"]
    search = (q or "").strip()
    if search:
        conditions.append(User.name.ilike(f"%{search}%"))

    count = await db.scalar(select(func.count(User.user_id)).where(*conditions)) or 0
    rows = (
        await db.execute(
            select(User, AccessRequest)
            .outerjoin(
                AccessRequest,
                and_(
                    AccessRequest.farmer_id == User.user_id,
                    AccessRequest.buyer_id == user.id,
                ),
            )
            .where(*conditions)
            .order_by(User.name.asc())
            .limit(100)
        )
    ).all()

    items = [
        FarmerDirectoryItem(
            user_id=farmer.user_id,
            name=farmer.name,
            request_id=request.request_id if request else None,
            request_status=request.status if request else None,
            requested_at=_utc(request.requested_at) if request else None,
        )
        for farmer, request in rows
    ]
    return {"total": count, "items": items}


@router.post("/requests", status_code=201, response_model=AccessRequestResponse)
async def create_request(
    body: AccessRequestIn,
    user: CurrentUser = Depends(require_role("buyer")),
    db: AsyncSession = Depends(get_db),
):
    farmer = await db.scalar(
        select(User).where(User.user_id == body.farmer_id, User.role == "farmer")
    )
    if farmer is None:
        raise HTTPException(404, "Farmer not found.")

    buyer = await db.scalar(select(User).where(User.user_id == user.id))
    if buyer is None:
        raise HTTPException(401, "This account no longer exists.")

    existing = await db.scalar(
        select(AccessRequest).where(
            AccessRequest.farmer_id == farmer.user_id,
            AccessRequest.buyer_id == user.id,
        )
    )
    if existing is not None:
        if existing.status == "approved":
            raise HTTPException(409, "You already have access to this farmer's records.")
        if existing.status == "pending":
            raise HTTPException(409, "Your access request is already waiting for the farmer's decision.")
        # rejected or revoked before: the buyer may politely ask again
        existing.status = "pending"
        existing.message = body.message
        existing.requested_at = datetime.now(timezone.utc).replace(tzinfo=None)
        existing.responded_at = None
        await db.commit()
        await db.refresh(existing)
        return {"request": _out(existing, farmer, buyer, reveal_buyer_contact=False)}

    request = AccessRequest(
        farmer_id=farmer.user_id,
        buyer_id=user.id,
        message=body.message,
        status="pending",
    )
    db.add(request)
    try:
        await db.commit()
    except IntegrityError:
        # two requests arrived at the same moment; the unique key kept only one row
        await db.rollback()
        raise HTTPException(409, "Your access request is already waiting for the farmer's decision.") from None
    await db.refresh(request)
    return {"request": _out(request, farmer, buyer, reveal_buyer_contact=False)}


@router.get("/requests", response_model=AccessListResponse)
async def my_requests(
    user: CurrentUser = Depends(require_role("buyer")),
    db: AsyncSession = Depends(get_db),
):
    """The buyer's own outgoing requests. No farmer contact details are exposed here."""
    items = await _list(db, AccessRequest.buyer_id == user.id, reveal_buyer_contact=False)
    return {"total": len(items), "items": items}


# -------------------------------------------------------------- farmer side

@router.get("/incoming", response_model=AccessListResponse)
async def incoming_requests(
    user: CurrentUser = Depends(require_role("farmer")),
    db: AsyncSession = Depends(get_db),
):
    """Requests addressed to this farmer. Buyer email/contact is shown so the farmer can verify them."""
    items = await _list(db, AccessRequest.farmer_id == user.id, reveal_buyer_contact=True)
    return {"total": len(items), "items": items}


@router.get("/buyers", response_model=AccessListResponse)
async def authorized_buyers(
    user: CurrentUser = Depends(require_role("farmer")),
    db: AsyncSession = Depends(get_db),
):
    """Buyers who currently have approved access, newest approval first."""
    items = await _list(
        db,
        and_(AccessRequest.farmer_id == user.id, AccessRequest.status == "approved"),
        reveal_buyer_contact=True,
    )
    return {"total": len(items), "items": items}


@router.post("/requests/{request_id}/respond", response_model=AccessRequestResponse)
async def respond_to_request(
    request_id: int,
    body: AccessDecisionIn,
    user: CurrentUser = Depends(require_role("farmer")),
    db: AsyncSession = Depends(get_db),
):
    request = await db.scalar(
        select(AccessRequest).where(
            AccessRequest.request_id == request_id,
            AccessRequest.farmer_id == user.id,  # ownership check: another farmer's request is invisible
        )
    )
    if request is None:
        raise HTTPException(404, "Access request not found.")
    if request.status != "pending":
        raise HTTPException(409, "This request has already been answered.")

    request.status = "approved" if body.action == "approve" else "rejected"
    request.responded_at = datetime.now(timezone.utc).replace(tzinfo=None)
    await db.commit()
    await db.refresh(request)
    farmer, buyer = await _people(db, request)
    return {"request": _out(request, farmer, buyer, reveal_buyer_contact=True)}


@router.post("/requests/{request_id}/revoke", response_model=AccessRequestResponse)
async def revoke_access(
    request_id: int,
    user: CurrentUser = Depends(require_role("farmer")),
    db: AsyncSession = Depends(get_db),
):
    request = await db.scalar(
        select(AccessRequest).where(
            AccessRequest.request_id == request_id,
            AccessRequest.farmer_id == user.id,
        )
    )
    if request is None:
        raise HTTPException(404, "Access permission not found.")
    if request.status != "approved":
        raise HTTPException(409, "This buyer does not currently have access.")

    request.status = "revoked"
    request.responded_at = datetime.now(timezone.utc).replace(tzinfo=None)
    await db.commit()
    await db.refresh(request)
    farmer, buyer = await _people(db, request)
    return {"request": _out(request, farmer, buyer, reveal_buyer_contact=True)}


@router.delete("/buyers/{buyer_id}")
async def revoke_buyer_by_id(
    buyer_id: int,
    user: CurrentUser = Depends(require_role("farmer")),
    db: AsyncSession = Depends(get_db),
):
    """Convenience endpoint for the farmer's "Authorized buyers" list."""
    request = await db.scalar(
        select(AccessRequest).where(
            AccessRequest.farmer_id == user.id,
            AccessRequest.buyer_id == buyer_id,
            AccessRequest.status == "approved",
        )
    )
    if request is None:
        raise HTTPException(404, "This buyer does not currently have access.")
    request.status = "revoked"
    request.responded_at = datetime.now(timezone.utc).replace(tzinfo=None)
    await db.commit()
    return {"ok": True}


@router.get("/summary", response_model=AccessSummaryOut)
async def summary(
    user: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Small counters for the navigation badge and the dashboard cards."""
    if user.role == "farmer":
        pending = await db.scalar(
            select(func.count(AccessRequest.request_id)).where(
                AccessRequest.farmer_id == user.id, AccessRequest.status == "pending"
            )
        )
        approved = await db.scalar(
            select(func.count(AccessRequest.request_id)).where(
                AccessRequest.farmer_id == user.id, AccessRequest.status == "approved"
            )
        )
        return {"pending_incoming": pending or 0, "approved_buyers": approved or 0}

    pending = await db.scalar(
        select(func.count(AccessRequest.request_id)).where(
            AccessRequest.buyer_id == user.id, AccessRequest.status == "pending"
        )
    )
    approved = await db.scalar(
        select(func.count(AccessRequest.request_id)).where(
            AccessRequest.buyer_id == user.id, AccessRequest.status == "approved"
        )
    )
    return {"pending_outgoing": pending or 0, "approved_farmers": approved or 0}
