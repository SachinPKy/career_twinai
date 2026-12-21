"""Opt-in, device-scoped Web Push. No client-provided notification content."""
import base64
from datetime import datetime
import hashlib
import json
import logging
import os
import time
from services import email_alerts as mail
from threading import Event, Lock, Thread
from urllib.parse import urlsplit

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec
from google.cloud.firestore_v1.base_query import FieldFilter
from py_vapid import Vapid
from pywebpush import webpush, WebPushException
import requests

from services.live_opportunities import STATE_DIR, UTC, active, feed, safe_url
from services.firebase_service import db_service

log = logging.getLogger(__name__)
TOPICS = ("external", "classes", "reminders")
HOSTS = {"fcm.googleapis.com", "updates.push.services.mozilla.com",
         "web.push.apple.com", "wns2-bl2p.notify.windows.com"}
key_lock = Lock()
key_file = STATE_DIR / "vapid.pem"


def signing_key():
    with key_lock:
        key_file.parent.mkdir(parents=True, exist_ok=True)
        if not key_file.exists():
            key = Vapid()
            key.generate_keys()
            try:
                with open(key_file, "xb", opener=lambda p, f: os.open(p, f, 0o600)) as out:
                    out.write(key.private_pem())
            except FileExistsError:
                pass
        return Vapid.from_pem(key_file.read_bytes())


def public_key():
    raw = signing_key().public_key.public_bytes(serialization.Encoding.X962,
                                              serialization.PublicFormat.UncompressedPoint)
    return base64.urlsafe_b64encode(raw).decode().rstrip("=")


def device_id(endpoint):
    return hashlib.sha256(endpoint.encode()).hexdigest()


def devices():
    return db_service._db().collection("webPushDevices")


def valid_device(info):
    endpoint = info.get("endpoint", "")
    if not safe_url(endpoint):
        return False
    url = urlsplit(endpoint)
    if (url.hostname not in HOSTS and not url.hostname.endswith(".notify.windows.com")) or url.fragment:
        return False
    if not url.path.startswith("/") or len(url.path) < 8:
        return False
    try:
        keys = info["keys"]
        raw = base64.urlsafe_b64decode(keys["p256dh"] + "==")
        ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), raw)
        return len(raw) == 65 and len(base64.urlsafe_b64decode(keys["auth"]+"==")) == 16
    except (ValueError, KeyError, TypeError):
        return False


class PushSession(requests.Session):
    def post(self, *args, **kwargs):
        return super().post(*args, allow_redirects=False, **kwargs)


def deliver(info, topic, count):
    if not valid_device(info):
        return False
    with PushSession() as session:
        webpush(subscription_info=info, data=json.dumps({"topic":topic,"count":count}),
                vapid_private_key=signing_key(), requests_session=session,
                vapid_claims={"sub":os.getenv("WEB_PUSH_CONTACT") or "mailto:careertwin@localhost"},
                ttl=1800 if topic == "reminders" else 3600, timeout=8)
    return True


def class_listing(doc, code, now):
    data = doc.to_dict()
    job = doc.reference.parent.id == "drives"
    link = data.get("sourceUrl" if job else "url","")
    date = data.get("deadline" if job else "date") or ""
    if (data.get("active") is not True or (not job and not date)
            or (not safe_url(link) and (job or link or data.get("mode") != "In person"))):
        return None
    row = dict(id=f"{code}/{doc.reference.parent.id}/{doc.id}", room=code, topic="classes",
               title=data.get("role" if job else "title","")[:200], url=link, date=date,
               provider=data.get("company" if job else "provider","")[:150],
               place=data.get("place",""), kind="Job" if job else data.get("kind","Workshop"),
               firstSeen=doc.create_time.timestamp(), author=data.get("createdBy"))
    row["dateLabel"] = "Deadline" if row["kind"] in ("Job","Internship") else "Starts"
    try:
        return row if row["title"] and active(row,now) else None
    except (ValueError, TypeError):
        return None


def reminder(doc):
    data = doc.to_dict()
    if not hasattr(data.get("due"),"timestamp") or not safe_url(data.get("url")):
        return None
    return dict(id=doc.id, topic="reminders", title=data["title"], provider="Study reminder",
                kind="Reminder", url=data["url"], firstSeen=data["due"].timestamp())


def pending(device, topic, rows, now):
    since = max(device["since"][topic], now - (1200 if topic == "reminders" else 86400))
    return [r for r in rows if r and since < r["firstSeen"] <= now
            and r.get("author") != device["uid"]]


class PushWorker:
    """One worker per deployment. Listeners exist only for opted-in accounts and their classes."""
    def __init__(self):
        self.stop = Event()
        self.lock = Lock()
        self.snapshots = {}
        self.watches = {}
        self.thread = None
        self.retry_at = {}

    def watch(self, key, query):
        if key in self.watches:
            return

        def changed(docs, changes, read_time):
            with self.lock:
                self.snapshots[key] = tuple(docs)
        self.watches[key] = query.on_snapshot(changed)

    def discard(self, key):
        self.watches.pop(key).unsubscribe()
        with self.lock:
            self.snapshots.pop(key, None)

    def read(self, key):
        with self.lock:
            return self.snapshots.get(key, ())

    def recipients(self):
        return self.read("devices") + self.read("mail")

    def sync(self, db, instance):
        self.watch("devices", devices().where(filter=FieldFilter("instance","==",instance)))
        wanted = {"devices"}
        if mail.config():
            self.watch("mail",db.collection("emailAlerts").where(filter=FieldFilter("instance","==",instance)))
            wanted.add("mail")
        elif "mail" in self.watches:
            self.discard("mail")
        by_user = {}
        rooms = db.collection("classrooms")
        for doc in self.recipients():
            data = doc.to_dict()
            uid, topics = data["uid"], data["since"]
            if "messages" in topics:
                key = ("messages",uid)
                wanted.add(key)
                self.watch(key, db.collection("users").document(uid).collection("messages").order_by(
                    "sentAt", direction="DESCENDING").limit(30))
            if "reminders" in topics:
                key = ("reminders",uid)
                wanted.add(key)
                self.watch(key, db.collection("students").document(uid).collection("reminders"))
            if "classes" in topics:
                key = ("rooms",uid)
                wanted.add(key)
                self.watch(key, rooms.where(filter=FieldFilter("members","array_contains",uid)))
                by_user[uid] = [r.id for r in self.read(key)]
                for code in by_user[uid]:
                    for name in ("campusEvents","drives"):
                        wanted.add((name,code))
                        self.watch((name,code),rooms.document(code).collection(name).where(
                            filter=FieldFilter("active","==",True)))
        for key in set(self.watches)-wanted:
            self.discard(key)
        return by_user

    def task_digest(self, db, snapshot, now):
        # Re-read opt-in and today's saved tasks just before the scheduled delivery.
        ref = snapshot.reference
        if ref.parent.id != "emailAlerts" or not mail.due_day(snapshot.to_dict(), now):
            return
        current = ref.get()
        prefs = current.to_dict() or {}
        if "tasks" not in prefs.get("since",{}):
            return
        day = mail.due_day(prefs,now)
        if not day:
            return
        plan=db.collection("students").document(prefs["uid"]).collection("dayPlans").document(day)
        rows=mail.task_rows(plan.get().to_dict() or {})
        if rows and not mail.send(prefs["uid"],"tasks",rows):
            raise RuntimeError("Task email unavailable")
        ref.update({"taskDay":day},option=db.write_option(last_update_time=current.update_time))

    def tick(self, db, instance, now):
        by_user = self.sync(db,instance)
        external, _ = feed.current(now)
        for snapshot in self.recipients():
            device = snapshot.to_dict()
            uid = device["uid"]
            for topic in device["since"]:
                if topic == "tasks":
                    key = (snapshot.reference.path,topic)
                    if self.retry_at.get(key,0) <= time.time():
                        try:
                            self.task_digest(db,snapshot,now)
                            self.retry_at.pop(key,None)
                        except Exception as exc:
                            self.retry_at[key]=time.time()+300
                            log.warning("Task reminder failed (%s). Retrying later.",type(exc).__name__)
                    continue
                if topic == "external":
                    rows = external
                elif topic == "messages":
                    rows = [mail.message_row(doc) for doc in self.read(("messages",uid))]
                elif topic == "reminders":
                    rows = [reminder(doc) for doc in self.read(("reminders",uid))]
                elif topic == "classes":
                    rows = [class_listing(doc, code, now) for code in by_user.get(uid,[])
                            for name in ("campusEvents","drives") for doc in self.read((name,code))]
                else:
                    continue
                new = pending(device, topic, rows, now.timestamp())
                key = (snapshot.reference.path,topic)
                if new and self.retry_at.get(key,0) <= time.time():
                    try:
                        self.notify(db,snapshot,topic,new)
                        self.retry_at.pop(key,None)
                    except Exception as exc:
                        self.retry_at[key] = time.time()+300
                        log.warning("Notification failed (%s). Retrying later.", type(exc).__name__)

    def notify(self, db, snapshot, topic, rows):
        # Re-read consent and membership immediately before dispatch.
        ref = snapshot.reference
        current = ref.get()
        data = current.to_dict()
        if not data or data["uid"] != snapshot.get("uid") or topic not in data["since"]:
            return
        rows = pending(data,topic,rows,datetime.now(UTC).timestamp())
        if topic in ("classes","messages"):
            allowed = {}
            for code in {r["room"] for r in rows}:
                room = db.collection("classrooms").document(code).get().to_dict() or {}
                if data["uid"] in room.get("members",[]):
                    allowed[code] = room
            rows = [r for r in rows if r["room"] in allowed and
                    (topic!="messages" or r["mentor"] in (allowed[r["room"]].get("owner"),allowed[r["room"]].get("second")))]
            if topic=="classes":
                rows=[dict(r,className=allowed[r["room"]].get("name","")) for r in rows
                      if r.get("author") in (allowed[r["room"]].get("owner"),allowed[r["room"]].get("second"))]
        if not rows:
            return
        unchanged = db.write_option(last_update_time=current.update_time)
        try:
            if ref.parent.id == "emailAlerts":
                if not mail.send(data["uid"],topic,rows):
                    raise RuntimeError("Email unavailable")
                ref.update({"since."+topic:max(r["firstSeen"] for r in rows)},option=unchanged)
            elif deliver(data["subscription"],topic,len(rows)):
                ref.update({"since."+topic:max(r["firstSeen"] for r in rows)},option=unchanged)
        except WebPushException as exc:
            if getattr(exc.response,"status_code",None) in (404,410):
                ref.delete(option=unchanged)
            else:
                log.warning("Browser push rejected. Will retry.")
        except requests.RequestException:
            log.warning("Push service unavailable. Will retry.")

    def run(self):
        try:
            while not self.stop.is_set():
                try:
                    now = datetime.now(UTC)
                    feed.refresh(now)
                    if db_service.firebase_initialized:
                        self.tick(db_service._db(), public_key(), datetime.now(UTC))
                except Exception as exc:
                    log.warning("Alert check unavailable (%s). Retrying.",type(exc).__name__)
                self.stop.wait(30)
        finally:
            for key in list(self.watches):
                self.discard(key)

    def start(self):
        if not self.thread or not self.thread.is_alive():
            self.stop.clear()
            self.thread = Thread(name="career-alerts",target=self.run,daemon=True)
            self.thread.start()

    def close(self):
        self.stop.set()
        if self.thread:
            self.thread.join(timeout=3)


worker = PushWorker()
