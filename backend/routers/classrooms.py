"""Class memberships are server-owned. A code can only grant student membership."""
import secrets
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor

from fastapi import APIRouter, Depends, HTTPException, Response
from firebase_admin import auth, firestore
from google.api_core.exceptions import AlreadyExists
from google.cloud.firestore_v1.base_query import FieldFilter
from pydantic import BaseModel, Field, ConfigDict
from services.access import Principal, authenticate
from services.firebase_service import db_service

router = APIRouter(prefix="/api/classes", tags=["Classes"])
alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


class Input(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, extra="forbid")


class NewClass(Input):
    name: str = Field(min_length=1, max_length=90)


class Join(Input):
    code: str = Field(min_length=10, max_length=10)
    confirm: bool = False


class Invite(Input):
    email: str = Field(min_length=3, max_length=254, pattern=r"^[^/\s@]+@[^/\s@]+\.[^/\s@]+$")


class Note(Input):
    text: str = Field(min_length=1, max_length=2000)


def verified(response: Response, actor: Principal = Depends(authenticate)):
    response.headers["Cache-Control"] = "private, no-store"
    if not actor.verified:
        raise HTTPException(403, "Verify your email to use classes.")
    return actor


def rooms():
    return db_service._db().collection("classrooms")


def room_ref(code):
    code = code.strip().upper()
    if len(code) != 10 or any(c not in alphabet for c in code):
        raise HTTPException(404, "Check the class code and try again.")
    return rooms().document(code)


def role(row, uid):
    if uid == row["owner"]:
        return "Mentor1"
    if uid == row.get("second"):
        return "Mentor2"
    if uid in row["members"]:
        return "Student"
    return None


def describe(code, row, uid):
    return {"code": code, "name": row["name"], "role": role(row, uid),
            "mentor1": row["ownerName"], "mentor2": row.get("secondName", ""),
            "count": len(row["members"])}


def memberships(uid, *, managed=False):
    result = {}
    terms = [("owner", "=="), ("second", "==")]
    if not managed:
        terms.append(("members", "array_contains"))
    for field, op in terms:
        for item in rooms().where(filter=FieldFilter(field, op, uid)).stream():
            result[item.id] = item.to_dict()
    return result


def change(code, update):
    ref = room_ref(code)

    @firestore.transactional
    def apply(tx):
        snap = ref.get(transaction=tx)
        if not snap.exists:
            raise HTTPException(404, "Class not found. Check the code.")
        row = snap.to_dict()
        edits = update(row, tx)
        if edits:
            tx.update(ref, edits)
            row.update(edits)
        return row
    return apply(db_service._db().transaction())


@router.get("")
def list_classes(actor: Principal = Depends(verified)):
    return sorted([describe(code, data, actor.uid)
                   for code, data in memberships(actor.uid).items()], key=lambda r: r["name"].casefold())


@router.post("")
def create(body: NewClass, actor: Principal = Depends(verified)):
    data = {"name": body.name, "owner": actor.uid, "ownerName": actor.name,
            "second": "", "secondName": "", "members": [], "createdAt": firestore.SERVER_TIMESTAMP}
    for _ in range(4):
        code = "".join(secrets.choice(alphabet) for _ in range(10))
        try:
            rooms().document(code).create(data)
            return describe(code, data, actor.uid)
        except AlreadyExists:
            continue
    raise HTTPException(503, "Unable to generate a code. Try again.")


@router.post("/join")
def join(body: Join, actor: Principal = Depends(verified)):
    def update(row, _):
        if role(row, actor.uid):
            raise HTTPException(409, "You already belong to this class.")
        if body.confirm:
            return {"members": [*row["members"], actor.uid]}

    row = change(body.code, update)
    return describe(body.code.upper(), row, actor.uid)


def assert_owner(row, actor):
    if row["owner"] != actor.uid:
        raise HTTPException(403, "Only Mentor1 can manage this class.")


@router.post("/{code}/mentor2")
def add_mentor(code: str, body: Invite, actor: Principal = Depends(verified)):
    # Reject non-owners before checking an email in the Firebase directory.
    current = room_ref(code).get()
    if not current.exists:
        raise HTTPException(404, "Class unavailable.")
    assert_owner(current.to_dict(), actor)
    unavailable = "Ask this person to sign in and verify their email first."
    try:
        user = auth.get_user_by_email(body.email)
    except (ValueError, auth.UserNotFoundError) as error:
        raise HTTPException(400, unavailable) from error
    if user.disabled or not user.email_verified or (user.custom_claims or {}).get("mustChange"):
        raise HTTPException(400, unavailable)

    def update(row, tx):
        assert_owner(row, actor)
        if row.get("second"):
            raise HTTPException(409, "Remove the current Mentor2 before adding another.")
        if role(row, user.uid):
            raise HTTPException(409, "Use a different account that is not a member of this class.")
        profile = db_service._db().collection("students").document(user.uid).get(
            transaction=tx, field_paths=["uid"])
        if not profile.exists:
            raise HTTPException(400, unavailable)
        return {"second": user.uid, "secondName": user.display_name or user.email}

    return describe(code, change(code, update), actor.uid)


@router.delete("/{code}/mentor2")
def remove_mentor(code: str, actor: Principal = Depends(verified)):
    def update(row, _):
        assert_owner(row, actor)
        return {"second": "", "secondName": ""}

    change(code, update)
    return {"removed": True}


@router.get("/{code}/members/{uid}")
def student_detail(code: str, uid: str, actor: Principal = Depends(verified)):
    ref = room_ref(code)
    snap = ref.get()
    row = snap.to_dict() or {}
    if (not snap.exists or role(row, actor.uid) not in ("Mentor1", "Mentor2")
            or uid not in row["members"]):
        raise HTTPException(403, "This member is no longer available.")
    result = db_service.get_student_by_id(uid)
    if result is None:
        raise HTTPException(404, "Record unavailable.")
    return result


@router.delete("/{code}/members/{uid}")
def remove_member(code: str, uid: str, actor: Principal = Depends(verified)):
    def update(row, _):
        kind = role(row, uid)
        if uid != actor.uid:
            assert_owner(row, actor)
        if kind == "Mentor2":
            return {"second": "", "secondName": ""}
        if kind != "Student":
            raise HTTPException(403, "This membership cannot be removed.")
        return {"members": [s for s in row["members"] if s != uid]}

    change(code, update)
    return {"removed": True}


@router.get("/people")
def people(code: str | None = None, actor: Principal = Depends(verified)):
    if code:
        ref = room_ref(code)
        snap = ref.get()
        if not snap.exists or role(snap.to_dict(), actor.uid) not in ("Mentor1", "Mentor2"):
            raise HTTPException(403, "You do not manage this class.")
        managed = {ref.id: snap.to_dict()}
    else:
        managed = memberships(actor.uid, managed=True)
    sources = defaultdict(list)
    for key, item in managed.items():
        for uid in item["members"]:
            sources[uid].append({"name": item["name"], "code": key, "role": role(item, actor.uid)})
    students = db_service._db().collection("students")
    refs = [students.document(uid) for uid in sources]

    def project(doc):
        result = db_service.career_record(doc.id, doc.to_dict(), doc.reference)
        result["classes"] = sources[doc.id]
        return result

    results = []
    with ThreadPoolExecutor(max_workers=6) as workers:
        for start in range(0, len(refs), 100):
            docs = db_service._db().get_all(refs[start:start+100])
            results.extend(workers.map(project, [d for d in docs if d.exists]))
    return sorted(results, key=lambda item: item["name"].casefold())


@router.post("/{code}/messages/{uid}")
def message(code: str, uid: str, body: Note, actor: Principal = Depends(verified)):
    def update(row, tx):
        kind = role(row, actor.uid)
        if kind not in ("Mentor1", "Mentor2") or uid not in row["members"]:
            raise HTTPException(403, "This member is no longer available.")
        ref = db_service._db().collection("users").document(uid).collection("messages").document()
        tx.create(ref, {"fromId": actor.uid, "fromName": actor.name, "fromRole": kind,
                        "className": row["name"], "classCode": code.upper(), "text": body.text,
                        "sentAt": firestore.SERVER_TIMESTAMP})
    change(code, update)
    return {"sent": True}
