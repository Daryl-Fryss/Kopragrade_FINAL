"""Server-side ownership and permission checks for farmer/buyer data.

These functions are the single source of truth for "may this user see this copra
record or photo?". They are called by every endpoint that returns a sample, an image or
a classification result. Hiding a button in the app is never enough on its own.

A record belongs to exactly one user. That owner can always see it (this is what makes a
buyer's own scans private to the buyer). A buyer can also see a farmer's records only when
that farmer has approved the buyer's access request.
"""
from sqlalchemy import Select, select
from sqlalchemy.ext.asyncio import AsyncSession

from ..models import AccessRequest, CopraImage, CopraSample


async def has_approved_access(db: AsyncSession, *, farmer_id: int, buyer_id: int) -> bool:
    """True only when that farmer has approved this buyer and not revoked it since."""
    found = await db.scalar(
        select(AccessRequest.request_id).where(
            AccessRequest.farmer_id == farmer_id,
            AccessRequest.buyer_id == buyer_id,
            AccessRequest.status == "approved",
        )
    )
    return found is not None


def approved_farmer_ids(buyer_id: int) -> Select:
    """Subquery: the farmers whose records this buyer is allowed to see."""
    return select(AccessRequest.farmer_id).where(
        AccessRequest.buyer_id == buyer_id,
        AccessRequest.status == "approved",
    )


async def farmer_id_for_image(db: AsyncSession, filename: str) -> int | None:
    """The owner of a saved copra photo, or None when it does not exist."""
    row = await db.execute(
        select(CopraSample.user_id)
        .select_from(CopraImage)
        .join(CopraSample, CopraSample.sample_id == CopraImage.sample_id)
        .where(CopraImage.image_path.endswith("/" + filename))
        .limit(1)
    )
    return row.scalar_one_or_none()


async def image_record_for_filename(
    db: AsyncSession, filename: str
) -> tuple[int, bytes | None] | None:
    """(owner id, stored JPEG bytes) for a photo, or None when it does not exist."""
    row = await db.execute(
        select(CopraSample.user_id, CopraImage.data)
        .select_from(CopraImage)
        .join(CopraSample, CopraSample.sample_id == CopraImage.sample_id)
        .where(CopraImage.image_path.endswith("/" + filename))
        .limit(1)
    )
    first = row.first()
    return None if first is None else (first[0], first[1])


async def can_view_farmer_records(db: AsyncSession, *, user_id: int, role: str, farmer_id: int) -> bool:
    """True when the user owns the record, or is a buyer approved by its farmer owner."""
    if user_id == farmer_id:
        return True  # the owner always sees their own samples, whatever their role
    if role == "buyer":
        return await has_approved_access(db, farmer_id=farmer_id, buyer_id=user_id)
    return False
