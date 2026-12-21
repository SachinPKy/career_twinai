"""One personal workspace per Firebase identity. Class roles are independent."""
from fastapi import APIRouter, Depends, HTTPException
from firebase_admin import firestore
from services.access import verified_claims
from services.firebase_service import db_service

router = APIRouter(prefix="/api/campus", tags=["Account"])


@router.post("/account")
def enroll_account(claims: dict = Depends(verified_claims)):
    provider = claims.get("firebase", {}).get("sign_in_provider")
    if (provider not in {"google.com", "password"} or claims.get("mustChange")
            or not claims.get("email") or "/" in claims["uid"]
            or (provider == "google.com" and not claims.get("email_verified"))):
        raise HTTPException(403, "Use a Google account or sign in with email.")
    db = db_service._db()
    uid = claims["uid"]
    student = db.collection("students").document(uid)
    user = db.collection("users").document(uid)
    profile = {"uid": uid, "id": uid, "email": claims["email"],
               "displayName": claims.get("name") or "", "skills": []}

    @firestore.transactional
    def enroll(transaction):
        snapshots = [ref.get(transaction=transaction) for ref in (student, user)]
        for ref, previous in zip((student, user), snapshots):
            if not previous.exists:
                transaction.create(ref, profile)
            else:
                data = previous.to_dict()
                # Preserve academic records, including those from earlier versions.
                updates = {k: v for k, v in profile.items()
                           if k in ("email", "uid", "id") and data.get(k) != v}
                if data.get("role", "student") != "student":
                    updates["role"] = firestore.DELETE_FIELD
                for key in ("password", "temp_password", "temporary_password", "permanent_password", "tempPassword", "passwordHash", "password_hash", "temporaryPassword"):
                    if key in data:
                        updates[key] = firestore.DELETE_FIELD
                if updates:
                    transaction.update(ref, updates)

    enroll(db.transaction())
    return {"uid": uid}
