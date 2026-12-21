"""Authenticated notification centre. Never return a push capability or private key."""
from datetime import datetime
import os
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Response
from firebase_admin import firestore
from google.cloud.firestore_v1.base_query import FieldFilter
from pydantic import BaseModel, Field

from routers.classrooms import memberships, rooms
from services import email_alerts as mail
from services.access import Principal, authenticate
from services.firebase_service import db_service
from services.live_opportunities import UTC, feed
from services.web_alerts import class_listing, deliver, device_id, devices, public_key, reminder, valid_device

router = APIRouter(prefix="/api/alerts", tags=["Notifications"])
Topic = Literal["external","classes","reminders"]


class Device(BaseModel):
    endpoint: str = Field(min_length=1, max_length=1500)


class Preferences(Device):
    topics: list[Topic] = Field(min_length=1, max_length=3)
    keys: dict[Literal["auth","p256dh"],str] = Field(max_length=2)


@router.get("")
def inbox(response: Response, actor: Principal = Depends(authenticate)):
    response.headers["Cache-Control"] = "private, no-store"
    now = datetime.now(UTC)
    public, missing = feed.current(now)
    items = [dict(row,topic="external") for row in public]
    if actor.verified:
        for code, room in memberships(actor.uid).items():
            if actor.uid not in room["members"]:
                continue
            for name in ("drives","campusEvents"):
                query = rooms().document(code).collection(name).where(filter=FieldFilter("active","==",True))
                for doc in query.stream():
                    row = class_listing(doc,code,now)
                    if row:
                        row.pop("author",None)
                        items.append(dict(row,source=room["name"]))
    student = db_service._db().collection("students").document(actor.uid)
    for doc in student.collection("reminders").stream():
        row = reminder(doc)
        if row:
            items.append(row)
    prefs=mail.preferences(actor.uid).get().to_dict() or {}
    return {"taskMinute":prefs.get("taskMinute",1140),"taskOffset":prefs.get("taskOffset"),
            "emailReady":bool(mail.config() and enabled()),"emailTopics":list(prefs.get("since",{})),
            "email":actor.email if actor.verified else "", "items":items, "unavailable":missing, "asOf":now.timestamp(),
            "verified":actor.verified, "publicKey":public_key() if enabled() else ""}


def enabled():
    return os.getenv("CAREERTWIN_ALERTS","1") != "0"


@router.post("/status")
def status(body: Device, actor: Principal = Depends(authenticate)):
    row = devices().document(device_id(body.endpoint)).get().to_dict() or {}
    if row.get("uid") == actor.uid and row.get("instance") == public_key():
        return {"topics":list(row["since"])}
    return {"topics":[]}


@router.put("/device")
def subscribe(body: Preferences, actor: Principal = Depends(authenticate)):
    if not enabled():
        raise HTTPException(503,"Browser notifications are disabled on this server.")
    info = {"endpoint":body.endpoint,"keys":body.keys}
    if not valid_device(info):
        raise HTTPException(422,"This push service is unsupported. Try Chrome, Edge, Firefox or Safari.")
    if "classes" in body.topics and not actor.verified:
        raise HTTPException(403,"Verify your email before enabling class notifications.")
    ref = devices().document(device_id(body.endpoint))
    now = datetime.now(UTC).timestamp()
    instance = public_key()

    @firestore.transactional
    def save(tx):
        previous = ref.get(transaction=tx).to_dict() or {}
        if previous and (previous.get("uid") != actor.uid or previous.get("subscription") != info):
            raise HTTPException(409,"Use a separate browser profile for this account.")
        since = {k:previous.get("since",{}).get(k,now) for k in body.topics}
        tx.set(ref,{"uid":actor.uid, "subscription":info,"since":since,"instance":instance,
                    "tested":previous.get("tested",0)})
        return {"topics":list(since)}
    return save(db_service._db().transaction())


def owned(endpoint, actor):
    ref = devices().document(device_id(endpoint))
    snap = ref.get()
    if not snap.exists or snap.get("uid") != actor.uid:
        return None
    return snap


@router.delete("/device")
def unsubscribe(body: Device, actor: Principal = Depends(authenticate)):
    snap = owned(body.endpoint, actor)
    if snap:
        snap.reference.delete(option=db_service._db().write_option(last_update_time=snap.update_time))
    return {"topics":[]}


@router.post("/test")
def test_alert(body: Device, actor: Principal = Depends(authenticate)):
    snap = owned(body.endpoint, actor)
    if not enabled() or not snap or snap.get("instance") != public_key():
        raise HTTPException(404,"Turn on browser notifications first.")
    now = datetime.now(UTC).timestamp()
    if now - snap.get("tested") < 30:
        raise HTTPException(429,"Wait 30 seconds before testing again.")
    try:
        snap.reference.update({"tested":now},option=db_service._db().write_option(last_update_time=snap.update_time))
        if not deliver(snap.get("subscription"),"test",1):
            raise ValueError()
    except Exception:
        raise HTTPException(503,"Test delivery failed. Check permissions or turn browser alerts off and on.") from None
    return {"sent":True}


class EmailSettings(BaseModel):
    topics: list[Literal["messages","classes","external","reminders","tasks"]] = Field(max_length=5)
    taskMinute: int = Field(default=1140, ge=0, le=1439)
    taskOffset: int = Field(default=330, ge=-720, le=840)


@router.put("/email")
def save_email(body: EmailSettings, actor: Principal = Depends(authenticate)):
    ref=mail.preferences(actor.uid)
    if not body.topics:
        ref.delete()
        return {"topics":[]}
    if not actor.verified:
        raise HTTPException(403,"Verify your sign-in email first.")
    now=datetime.now(UTC).timestamp()

    @firestore.transactional
    def update(tx):
        current=ref.get(transaction=tx).to_dict() or {}
        since={k:current.get("since",{}).get(k,now) for k in body.topics}
        tx.set(ref,{"uid":actor.uid,"instance":public_key(),"since":since,"tested":current.get("tested",0),
                    "taskMinute":body.taskMinute,"taskOffset":body.taskOffset,"taskDay":current.get("taskDay","")})
        return {"topics":list(since)}
    return update(db_service._db().transaction())


@router.post("/email/test")
def test_email(actor: Principal = Depends(authenticate)):
    if not enabled() or not mail.config():
        raise HTTPException(503,"The app mailbox has not been connected.")
    snap=mail.preferences(actor.uid).get()
    if not actor.verified or not snap.exists:
        raise HTTPException(403,"Save email preferences for your verified address first.")
    now=datetime.now(UTC).timestamp()
    if now-snap.get("tested")<60:
        raise HTTPException(429,"Wait one minute before testing again.")
    try:
        snap.reference.update({"tested":now},option=db_service._db().write_option(last_update_time=snap.update_time))
        if not mail.send(actor.uid,"test",[]):
            raise ValueError()
    except Exception:
        raise HTTPException(503,"Could not send email. Check the app mailbox settings.") from None
    return {"sent":True}
