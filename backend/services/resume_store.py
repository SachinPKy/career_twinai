"""Atomic, owner-scoped persistence of reviewed résumé data."""
import hashlib
from datetime import date
from typing import Annotated, Literal

from fastapi import HTTPException
from firebase_admin import firestore
from pydantic import BaseModel, ConfigDict, Field, model_validator
from services.firebase_service import db_service

Short = Annotated[str, Field(max_length=300)]
Skill = Annotated[str, Field(min_length=1, max_length=100)]


class Reviewed(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True, allow_inf_nan=False)


class Details(Reviewed):
    email: Short = ""
    summary: str = Field(default="", max_length=6000)
    objective: str = Field(default="", max_length=3000)
    education: str = Field(default="", max_length=9000)
    languages: str = Field(default="", max_length=1500)
    achievements: str = Field(default="", max_length=8000)
    softSkills: str = Field(default="", max_length=3000)
    links: str = Field(default="", max_length=4000)
    other: str = Field(default="", max_length=16000)


class Profile(Reviewed):
    displayName: Short = Field(min_length=1)
    phoneNumber: Short = ""
    collegeName: Short = ""
    departmentName: Short = ""
    batch: Short = ""
    careerPath: Short = ""
    githubUrl: Short = ""
    linkedinUrl: Short = ""
    location: Short = ""
    currentGpa: float = Field(ge=0, le=10)
    currentSemesterNum: int = Field(ge=1, le=8)
    skills: list[Skill] = Field(max_length=300)
    skillProficiencies: dict[Skill, int] = Field(max_length=300)


class Entry(Reviewed):
    id: str = Field(default="", pattern=r"^(?:resume_[a-f0-9]{32})?$")
    type: Literal["PROJECT","INTERNSHIP","EXPERIENCE","COURSE","WORKSHOP","CERTIFICATION","TRAINING","HACKATHON"]
    title: Short = Field(min_length=1)
    organization: Short = ""
    workUrl: str = Field(default="", max_length=1500)
    outcome: str = Field(default="", max_length=6000)
    semester: int | None = Field(default=None, ge=1, le=8)
    dateLabel: Short = ""
    startDate: Short = ""
    completionDate: Short = ""
    duration: float | None = Field(default=None, gt=0, le=100000)
    durationUnit: Literal["","hours","days","weeks","months","years"] = ""
    skillsEarned: list[Skill] = Field(default_factory=list, max_length=100)

    @model_validator(mode="after")
    def dates(self):
        start = date.fromisoformat(self.startDate) if self.startDate else None
        end = date.fromisoformat(self.completionDate) if self.completionDate else None
        if end and (end > date.today() or (start and start > end)):
            raise ValueError("Check the dates for " + self.title)
        if self.duration and not self.durationUnit:
            raise ValueError("Choose a duration unit.")
        return self


class Import(Reviewed):
    profile: Profile
    sections: Details
    entries: list[Entry] = Field(max_length=100)
    revision: int = Field(ge=0)


def refs(uid):
    student = db_service._db().collection("students").document(uid)
    return student, student.collection("resume").document("private"), student.collection("activities")


def read_resume(uid):
    _, private, activities = refs(uid)
    data = private.get().to_dict() or {}
    keys = data.get("items", [])
    docs = db_service._db().get_all([activities.document(k) for k in keys]) if keys else []
    entries = {s.id: {k:v for k,v in s.to_dict().items() if k in Entry.model_fields}
               for s in docs if s.exists}
    return {"revision":data.get("revision", 0), "sections":data.get("sections", {}),
            "entries":[entries[k] for k in keys if k in entries]}


def identity(row):
    parts = [" ".join(str(row.get(k) or "").casefold().split()) for k in ("type","title","organization")]
    return "|".join(parts)


def save_resume(uid, data):
    db = db_service._db()
    student, private, activities = refs(uid)
    user = db.collection("users").document(uid)
    profile = data.profile.model_dump()
    levels = {k:v for k,v in profile["skillProficiencies"].items() if 0 < v <= 100 and k in profile["skills"]}
    profile.update(name=profile["displayName"], department=profile["departmentName"],
                   current_semester=profile["currentSemesterNum"], cgpa=profile["currentGpa"],
                   applicantRole=profile["careerPath"], target_role=profile["careerPath"],
                   skillProficiencies=levels, skill_levels={k:v*20 if v<=5 else v for k,v in levels.items()},
                   profileComplete=all(profile[k] for k in ("departmentName","collegeName","batch","careerPath")),
                   updatedAt=firestore.SERVER_TIMESTAMP)

    @firestore.transactional
    def commit(tx):
        previous=private.get(transaction=tx).to_dict() or {}
        if previous.get("revision",0)!=data.revision:
            raise HTTPException(409,"This résumé was changed in another window. Reopen your profile before saving.")
        old=set(previous.get("items", []))
        actual={a.id:a.to_dict() for a in activities.stream(transaction=tx)}
        manual={identity(item) for key,item in actual.items() if key not in old}
        items={}
        seen=set()
        skipped=0
        for entry in data.entries:
            record=entry.model_dump()
            sig=identity(record)
            if sig in manual or sig in seen:
                skipped+=1
                continue
            seen.add(sig)
            key=entry.id or "resume_"+hashlib.sha256(sig.encode()).hexdigest()[:32]
            if (entry.id and key not in old) or (key in actual and key not in old) or key in items:
                raise HTTPException(409,"Review duplicate entries or reload your profile.")
            record.update(id=key, source="resume",certificateScreened=False,certificateStatus="NOT_SCREENED",
                          createdAt=actual.get(key,{}).get("createdAt",firestore.SERVER_TIMESTAMP))
            items[key]=record
        for key in old-items.keys():
            if actual.get(key,{}).get("source")=="resume":
                tx.delete(activities.document(key))
        for key,record in items.items():
            tx.set(activities.document(key),record)
        tx.set(private,{"revision":data.revision+1,"sections":data.sections.model_dump(),
                        "items":list(items),"updatedAt":firestore.SERVER_TIMESTAMP})
        for ref in (student,user):
            tx.set(ref,profile,merge=list(profile.keys()))
        return {"saved":len(items),"skipped":skipped,"revision":data.revision+1}

    return commit(db.transaction())
