"""Account-level notifications. Only verified Firebase addresses can receive mail."""
from datetime import timezone, timedelta
from email.message import EmailMessage
from email.utils import formataddr
import os
from pathlib import Path
import re
import smtplib
import ssl
from urllib.parse import urlsplit

from dotenv import dotenv_values
from firebase_admin import auth
from services.firebase_service import db_service

CONFIG = Path(__file__).resolve().parents[2] / "private" / "mail.env"
TITLES = {"tasks":"Today’s unfinished tasks","messages":"New mentor message", "reminders":"Study reminder",
          "classes":"New class opportunities", "external":"New opportunities",
          "test":"Email notifications are working"}


def config():
    values = dotenv_values(CONFIG,interpolate=False) if CONFIG.exists() else {}
    def read(key,default=""):
        return os.getenv(key) or values.get(key) or default
    sender = read("MAIL_FROM")
    origin = read("CAREERTWIN_PUBLIC_URL","http://localhost:8000").rstrip("/")
    url = urlsplit(origin)
    port = read("SMTP_PORT","465")
    if (not re.fullmatch(r"[^@\s,<>]+@[^@\s,<>]+\.[^@\s,<>]+",sender)
            or not read("SMTP_HOST") or not read("SMTP_PASSWORD")
            or port not in ("465","587") or not url.hostname or url.username
            or (url.scheme != "https" and origin!="http://localhost:8000")):
        return None
    return dict(host=read("SMTP_HOST"),port=int(port),sender=sender,
                user=read("SMTP_USER",sender),password=read("SMTP_PASSWORD"),origin=origin)


def preferences(uid):
    return db_service._db().collection("emailAlerts").document(uid)


def message_row(doc):
    row=doc.to_dict()
    if not row.get("classCode") or not hasattr(row.get("sentAt"),"timestamp"):
        return None
    return dict(room=row["classCode"],mentor=row["fromId"],title=row["fromName"],
                firstSeen=row["sentAt"].timestamp())


def due_day(settings, now):
    local = now.astimezone(timezone(timedelta(minutes=settings["taskOffset"])))
    minute = settings["taskMinute"]
    day = local.date().isoformat()
    due = local.replace(hour=minute//60, minute=minute%60, second=0, microsecond=0)
    if (day != settings.get("taskDay") and settings["since"]["tasks"] < due.timestamp()
            and due <= local < due + timedelta(minutes=30)):
        return day
    return None


def task_rows(plan):
    done = {s.strip() for s in plan.get("completed",[]) if isinstance(s,str)}
    tasks = dict.fromkeys(s.strip() for s in plan.get("tasks",[]) if isinstance(s,str) and s.strip())
    return [{"title":s} for s in tasks if s not in done]


def make_message(cfg, address, topic, rows):
    msg=EmailMessage()
    msg["From"]=formataddr(("CareerTwin",cfg["sender"]))
    msg["To"]=address
    msg["Subject"]="CareerTwin · "+TITLES[topic]
    def label(s):
        return re.sub(r"(?:https?://|www\.)\S+", "[link]", " ".join(str(s).split()))[:150]
    if topic=="messages":
        names=", ".join(dict.fromkeys(label(r["title"]) for r in rows[:5]))
        body=f"You have a new message from {names}. Open Profile → Messages in CareerTwin to read it."
    elif topic=="tasks":
        count=len(rows)
        body=f"You have {count} unfinished "+("task" if count==1 else "tasks")+" on today’s checklist."
        body+="".join("\n• "+label(r["title"]) for r in rows[:10])
        if count>10:
            body+=f"\nPlus {count-10} more."
        body+="\n\nOpen Home → Today’s checklist to mark your work as done."
    elif topic=="test":
        body="Your verified email can receive CareerTwin notifications."
    else:
        body="Your study session is due." if topic=="reminders" else f"New listings available in CareerTwin ({len(rows)})."
        for r in rows[:8]:
            body+="\n\n• "+label(r["title"])
            if topic!="reminders":
                body+=" — "+label(r.get("provider",""))
            if r.get("date"):
                body+="\n  "+r.get("dateLabel","Date")+" "+r["date"]
            if topic=="classes":
                body+="\n  "+label(r.get("className",""))+" · "+label(r["kind"])
                if r.get("place"):
                    body+="\n  "+label(r["place"])
                body+="\n  Open Notifications → My classes for details."
            if topic=="external":
                body+="\n  "+r["url"]
    msg.set_content(body+"\n\nOpen CareerTwin\n"+cfg["origin"]+"/\n\nManage email preferences under Notifications → Email alerts.")
    return msg


def send(uid,topic,rows):
    cfg=config()
    if not cfg:
        return False
    user=auth.get_user(uid)
    if not user.email_verified or user.disabled or not user.email:
        return False
    msg=make_message(cfg,user.email,topic,rows)
    context=ssl.create_default_context()
    if cfg["port"]==465:
        connection=smtplib.SMTP_SSL(cfg["host"],465,timeout=12,context=context)
    else:
        connection=smtplib.SMTP(cfg["host"],587,timeout=12)
    with connection as server:
        if cfg["port"]==587:
            server.starttls(context=context)
        server.login(cfg["user"],cfg["password"])
        server.send_message(msg,from_addr=cfg["sender"],to_addrs=[user.email])
    return True
