"""GET /api/images/{filename} - authenticated copra photos.

The old public /images mount let anyone who knew a stored file name open the photo.
Every image now goes through this endpoint, which checks that the caller owns the sample,
or is a buyer approved by the farmer who owns it. Unauthorized callers get a 404
so the endpoint does not even confirm that the photo exists.
"""
import re
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import FileResponse
from sqlalchemy.ext.asyncio import AsyncSession

from ..config import settings
from ..database import get_db
from ..deps import CurrentUser, get_current_user
from ..services.access_control import can_view_farmer_records, farmer_id_for_image

router = APIRouter(prefix="/api/images", tags=["images"])

# Exactly the random names written by the classifier: 32 hex characters + .jpg/.png
SAFE_NAME = re.compile(r"^[a-f0-9]{32}\.(jpg|png)$")
MEDIA_TYPES = {".jpg": "image/jpeg", ".png": "image/png"}


@router.get("/{filename}")
async def get_copra_image(
    filename: str,
    user: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not SAFE_NAME.fullmatch(filename):
        raise HTTPException(404, "Image not found.")

    farmer_id = await farmer_id_for_image(db, filename)
    if farmer_id is None:
        raise HTTPException(404, "Image not found.")

    allowed = await can_view_farmer_records(
        db, user_id=user.id, role=user.role, farmer_id=farmer_id
    )
    if not allowed:
        raise HTTPException(404, "Image not found.")

    path: Path = settings.images_dir / filename
    if not path.is_file():
        raise HTTPException(404, "Image not found.")

    return FileResponse(
        path,
        media_type=MEDIA_TYPES.get(path.suffix.lower(), "application/octet-stream"),
        headers={"Cache-Control": "private, max-age=60"},
    )
