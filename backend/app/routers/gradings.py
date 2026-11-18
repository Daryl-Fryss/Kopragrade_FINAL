"""GET /api/gradings/{id}

The owner of a sample always sees it. A buyer sees a farmer's grading only when that
farmer has approved the buyer's access request. A buyer's own scan is private: no other
buyer and no farmer can open it. Knowing (or guessing) a record id is not enough.
"""
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..deps import CurrentUser, get_current_user
from ..schemas import GradingResponse
from ..services.access_control import can_view_farmer_records
from ..services.grading_queries import find_grading_by_id

router = APIRouter(prefix="/api/gradings", tags=["gradings"])


@router.get("/{grading_id}", response_model=GradingResponse)
async def get_grading(
    grading_id: int, user: CurrentUser = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    grading = await find_grading_by_id(db, grading_id)
    if grading is None:
        raise HTTPException(404, "Grading not found.")

    farmer_id = grading["farmer"]["user_id"]
    allowed = await can_view_farmer_records(
        db, user_id=user.id, role=user.role, farmer_id=farmer_id
    )
    if not allowed:
        if grading["owner_role"] == "buyer":
            raise HTTPException(403, "You can only view your own copra scans.")
        if user.role == "farmer":
            raise HTTPException(403, "You can only view your own gradings.")
        raise HTTPException(
            403,
            "You do not have permission to view this farmer's records. "
            "Send an access request and wait for the farmer to approve it.",
        )
    return {"grading": grading}
