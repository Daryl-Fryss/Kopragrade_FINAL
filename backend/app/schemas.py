"""Request and response shapes (Pydantic)."""
import re
from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, field_validator

from .constants import ROLES

EMAIL_RE = re.compile(r"^[^\s@]+@[^\s@]+\.[^\s@]+$")
USERNAME_RE = re.compile(r"^[A-Za-z0-9_.-]{3,50}$")


def _clean_name(value: str) -> str:
    value = value.strip()
    if not 2 <= len(value) <= 100:
        raise ValueError("Name must be 2 to 100 characters.")
    return value


def _check_password_policy(value: str) -> str:
    if len(value) < 8:
        raise ValueError("Password must be at least 8 characters.")
    # bcrypt only uses the first 72 bytes, so longer passwords are rejected outright.
    if len(value.encode("utf-8")) > 72:
        raise ValueError("Password is too long (max 72 bytes).")
    return value


# ---------- requests ----------
class RegisterIn(BaseModel):
    name: str
    email: str
    password: str
    role: str
    username: str | None = None

    @field_validator("name")
    @classmethod
    def _name(cls, v: str) -> str:
        return _clean_name(v)

    @field_validator("email")
    @classmethod
    def _email(cls, v: str) -> str:
        v = v.strip().lower()
        if len(v) > 255 or not EMAIL_RE.match(v):
            raise ValueError("Please enter a valid email address.")
        return v

    @field_validator("password")
    @classmethod
    def _password(cls, v: str) -> str:
        return _check_password_policy(v)

    @field_validator("role")
    @classmethod
    def _role(cls, v: str) -> str:
        if v not in ROLES:
            raise ValueError('Role must be "farmer" or "buyer".')
        return v

    @field_validator("username")
    @classmethod
    def _username(cls, v: str | None) -> str | None:
        if v is not None and not USERNAME_RE.match(v):
            raise ValueError("Username must be 3-50 characters: letters, numbers, dot, dash or underscore.")
        return v


class LoginIn(BaseModel):
    email: str = ""
    password: str = ""


class ChangePasswordIn(BaseModel):
    current_password: str
    new_password: str

    @field_validator("new_password")
    @classmethod
    def _new_password(cls, v: str) -> str:
        return _check_password_policy(v)


class ForgotPasswordIn(BaseModel):
    email: str = ""


class ResetPasswordIn(BaseModel):
    token: str
    new_password: str

    @field_validator("new_password")
    @classmethod
    def _new_password(cls, v: str) -> str:
        return _check_password_policy(v)


class MessageResponse(BaseModel):
    message: str


class ProfileIn(BaseModel):
    name: str
    contact: str | None = None

    @field_validator("name")
    @classmethod
    def _name(cls, v: str) -> str:
        return _clean_name(v)

    @field_validator("contact")
    @classmethod
    def _contact(cls, v: str | None) -> str | None:
        if v is None:
            return None
        v = v.strip()
        if len(v) > 50:
            raise ValueError("Contact info must be text of at most 50 characters.")
        return v or None


class AccessRequestIn(BaseModel):
    farmer_id: int
    message: str | None = None

    @field_validator("farmer_id")
    @classmethod
    def _farmer_id(cls, v: int) -> int:
        if not 1 <= v <= 2147483647:
            raise ValueError("Please choose a valid farmer.")
        return v

    @field_validator("message")
    @classmethod
    def _message(cls, v: str | None) -> str | None:
        if v is None:
            return None
        v = v.strip()
        if len(v) > 255:
            raise ValueError("The message must be at most 255 characters.")
        return v or None


class AccessDecisionIn(BaseModel):
    action: Literal["approve", "reject"]


# ---------- responses ----------
class UserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    user_id: int
    username: str
    name: str
    email: str
    role: str
    contact: str | None = None


class UserResponse(BaseModel):
    user: UserOut


class LoginResponse(BaseModel):
    token: str
    user: UserOut


class FarmerOut(BaseModel):
    user_id: int
    name: str


class GradingOut(BaseModel):
    id: int
    sample_code: str
    date_collected: date
    image_url: str
    grade: str
    grade_description: str | None = None
    confidence_score: float
    needs_review: bool
    classified_at: datetime
    recommendation: str  # created from the grade by the API; not stored in the database
    farmer: FarmerOut
    owner_role: str  # "farmer" for a farmer's sample, "buyer" for a buyer's own scan


class GradingResponse(BaseModel):
    grading: GradingOut


class HistoryResponse(BaseModel):
    total: int
    limit: int
    offset: int
    items: list[GradingOut]


class AccessPartyOut(BaseModel):
    user_id: int
    name: str
    email: str | None = None
    contact: str | None = None


class AccessRequestOut(BaseModel):
    request_id: int
    status: str
    message: str | None = None
    requested_at: datetime
    responded_at: datetime | None = None
    farmer: AccessPartyOut
    buyer: AccessPartyOut


class AccessRequestResponse(BaseModel):
    request: AccessRequestOut


class AccessListResponse(BaseModel):
    total: int
    items: list[AccessRequestOut]


class FarmerDirectoryItem(BaseModel):
    user_id: int
    name: str
    request_id: int | None = None
    request_status: str | None = None
    requested_at: datetime | None = None


class FarmerDirectoryResponse(BaseModel):
    total: int
    items: list[FarmerDirectoryItem]


class AccessSummaryOut(BaseModel):
    pending_incoming: int = 0
    approved_buyers: int = 0
    pending_outgoing: int = 0
    approved_farmers: int = 0
