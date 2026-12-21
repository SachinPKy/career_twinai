"""Authorize every application route against a verified Firebase identity."""
from dataclasses import dataclass

from fastapi import Depends, HTTPException, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from firebase_admin import auth
from services.firebase_service import db_service

bearer = HTTPBearer(auto_error=False)


@dataclass(frozen=True)
class Principal:
    uid: str
    role: str
    name: str
    verified: bool = False
    email: str = ""


def verified_claims(token: HTTPAuthorizationCredentials | None = Depends(bearer)) -> dict:
    if not token:
        raise HTTPException(401, "Sign in to continue.")
    if not db_service.firebase_initialized:
        raise HTTPException(503, "Campus authentication unavailable.")
    try:
        return auth.verify_id_token(token.credentials, check_revoked=True, clock_skew_seconds=10)
    except Exception as error:
        raise HTTPException(401, "Sign in again to continue.") from error

def authenticate(claims: dict = Depends(verified_claims)) -> Principal:
    uid = claims["uid"]
    if claims.get("mustChange") or "/" in uid:
        raise HTTPException(403, "Please sign in with an active account.")
    profile = db_service._db().collection("students").document(uid).get(
        field_paths=["uid", "displayName", "name"])
    if not profile.exists:
        raise HTTPException(403, "Sign in again to set up your account.")
    fields = profile.to_dict() or {}
    name = fields.get("displayName") or fields.get("name") or claims.get("name")
    if not isinstance(name, str) or not name.strip():
        name = claims.get("email") or "CareerTwin member"
    # Legacy project-wide claims are never used for access to other people.
    return Principal(uid, "student", name.strip()[:150], claims.get("email_verified") is True,
                     claims.get("email", ""))


def require_owner(principal: Principal, student_id: str) -> None:
    if student_id != principal.uid:
        raise HTTPException(403, "Access requires your own account.")


def authorize(request: Request, principal: Principal = Depends(authenticate)) -> Principal:
    if "student_id" in request.path_params:
        require_owner(principal, request.path_params["student_id"])
    return principal


def placement_only(claims: dict = Depends(verified_claims)) -> None:
    # Historical research reports are separate from class administration.
    if claims.get("researchAdmin") is not True:
        raise HTTPException(403, "Research access required.")
