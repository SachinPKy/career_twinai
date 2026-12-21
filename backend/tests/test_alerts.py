import base64
from datetime import datetime, timedelta
import os
from pathlib import Path
import tempfile
import time
import unittest
from unittest.mock import patch
from uuid import uuid4

from fastapi import FastAPI
from fastapi.testclient import TestClient
from google.cloud.firestore import Client
from google.auth.credentials import AnonymousCredentials
from requests import Response

from routers import alerts
from services import web_alerts as push
from services.firebase_service import db_service
from services.live_opportunities import UTC, PublicFeed, parse, safe_url, SOURCES
from services.access import authenticate, Principal


class FeedTests(unittest.TestCase):
    def setUp(self):
        self.tmp = self.enterContext(tempfile.TemporaryDirectory())
        self.now = datetime.now(UTC)
        self.job = dict(id=1, title="Data Intern",location={"name":"Kochi, India"},
                        absolute_url="https://job-boards.greenhouse.io/test/jobs/1")

    def test_filters_and_expiry(self):
        jobs = [self.job,dict(self.job,id=2,title="Internal audit"),dict(self.job,id=3,absolute_url="file:///bad")]
        self.assertEqual(len(parse("Enterpret",{"jobs":jobs},self.now)),1)
        self.assertFalse(safe_url("https://me@example.org/path"))
        self.assertFalse(safe_url("https://127.0.0.1/path"))
        event = dict(id=1, name="Codefest",format="online",organizer="Example",
                     url="https://example.org/events/1",deadline=self.now.isoformat())
        data = {"events":[event]}
        self.assertEqual(parse("GTM Hackathons",data,self.now),[])
        self.assertEqual(len(parse("GTM Hackathons",data,self.now-timedelta(seconds=1))),1)

    def test_no_initial_flood_dedup_outage_and_restart(self):
        path = Path(self.tmp)/"feed.json"
        feed = PublicFeed(path)
        jobs = [self.job]
        def fetch(source):
            if source!="Enterpret":
                raise ValueError("offline")
            return {"jobs":jobs}
        feed.refresh(self.now,fetch)
        first,missing=feed.current(self.now)
        self.assertEqual(first[0]["firstSeen"],0)
        self.assertEqual(len(missing),len(SOURCES)-1)
        jobs.append(dict(self.job,id=2,title="Design Intern"))
        later = self.now+timedelta(hours=1,seconds=1)
        feed=PublicFeed(path)
        feed.refresh(later,fetch)
        rows,_=feed.current(later)
        self.assertEqual([r["firstSeen"] for r in rows],[later.timestamp(),0])
        feed.refresh(later+timedelta(hours=1),lambda _:None)
        self.assertEqual(feed.current(later+timedelta(hours=1))[0],[])

    def test_push_transport_uses_only_known_endpoints_and_never_redirects(self):
        self.enterContext(patch.object(push,"key_file",Path(self.tmp)/"key.pem"))
        endpoint = "https://fcm.googleapis.com/fcm/send/example"
        body = {"endpoint":endpoint,"keys":{"p256dh":push.public_key(),
                "auth":base64.urlsafe_b64encode(os.urandom(16)).decode().rstrip("=")}}
        response=Response()
        response.status_code=201
        with patch("requests.Session.post",return_value=response) as send:
            self.assertFalse(push.deliver(dict(body,endpoint="https://fcm.googleapis.com.example.org/push/test"),"test",1))
            self.assertFalse(push.deliver(dict(body,endpoint="https://example.org@fcm.googleapis.com/push/test"),"test",1))
            self.assertTrue(push.deliver(body,"test",1))
            send.assert_called_once()
            self.assertFalse(send.call_args.kwargs["allow_redirects"])
            self.assertIn("authorization",{k.lower() for k in send.call_args.kwargs["headers"]})


@unittest.skipUnless(os.environ.get("FIRESTORE_EMULATOR_HOST")=="127.0.0.1:8791","Local emulator only")
class DeviceTests(unittest.TestCase):
    def setUp(self):
        tmp=self.enterContext(tempfile.TemporaryDirectory())
        self.enterContext(patch.object(push,"key_file",Path(tmp)/"key.pem"))
        self.db=Client(project="demo-ct-"+uuid4().hex[:10], credentials=AnonymousCredentials())
        self.addCleanup(self.db.close)
        self.enterContext(patch.object(db_service,"_db",return_value=self.db))
        self.enterContext(patch.object(push.feed,"current",return_value=([],[])))
        self.app=FastAPI()
        self.app.include_router(alerts.router)
        self.actor=Principal("anna","student","Anna",verified=True)
        self.client=self.enterContext(TestClient(self.app))
        self.device={"endpoint":"https://fcm.googleapis.com/fcm/send/fake-device",
                     "keys":{"p256dh":push.public_key(),"auth":"A"*22},
                     "topics":["external","classes","reminders"]}
        self.identity={"endpoint":self.device["endpoint"]}
        self.send=self.enterContext(patch.object(push,"deliver",return_value=True))
        self.test_send=self.enterContext(patch.object(alerts,"deliver",return_value=True))

    def subscribe(self):
        self.app.dependency_overrides[authenticate]=lambda:self.actor
        res=self.client.put("/api/alerts/device",json=self.device)
        self.assertEqual(res.status_code,200,res.text)

    def test_auth_ownership_and_unsubscribe(self):
        self.assertEqual(self.client.get("/api/alerts").status_code,401)
        self.subscribe()
        url="/api/alerts/"
        self.assertEqual(self.client.post(url+"test",json=self.identity).status_code,200)
        self.assertEqual(self.client.post(url+"test",json=self.identity).status_code,429)
        self.actor=Principal("b","student","B",verified=True)
        self.assertEqual(self.client.post(url+"status",json=self.identity).json()["topics"],[])
        self.assertEqual(self.client.put(url+"device",json=self.device).status_code,409)
        self.assertEqual(self.client.post(url+"test",json=self.identity).status_code,404)
        self.client.request("DELETE",url+"device",json=self.identity)
        self.actor=Principal("anna","student","Anna",verified=True)
        self.assertEqual(len(self.client.post(url+"status",json=self.identity).json()["topics"]),3)
        self.client.request("DELETE",url+"device",json=self.identity)
        self.assertFalse(list(push.devices().stream()))

    def test_watch_deliver_once_and_revoke(self):
        self.subscribe()
        room=self.db.document("classrooms/ABCD")
        room.set({"owner":"other","members":["anna"],"name":"Test room"})
        worker=push.PushWorker()
        self.addCleanup(lambda:[worker.discard(k) for k in list(worker.watches)])
        now=datetime.now(UTC)
        row=dict(active=True,url="https://example.org/workshop",kind="Workshop",title="Course",
                 provider="Demo",date=(now+timedelta(days=2)).date().isoformat(),createdBy="other")
        room.collection("campusEvents").document("a").set(row)
        room.collection("campusEvents").document("old").set(dict(row,date="2020-01-01"))
        room.collection("campusEvents").document("off").set(dict(row,active=False))
        self.db.document("students/anna/reminders/due").set(dict(title="Study",url=row["url"],due=now))
        self.db.document("students/b/reminders/due").set(dict(title="Hidden",url=row["url"],due=now))
        entries=self.client.get("/api/alerts").json()["items"]
        self.assertEqual({e["title"] for e in entries},{"Course","Study"})
        self.assertEqual(len(entries),2)
        instance=push.public_key()
        for _ in range(50):
            worker.tick(self.db,instance,datetime.now(UTC))
            if self.send.call_count==2:
                break
            time.sleep(.1)
        self.assertEqual({c.args[1] for c in self.send.call_args_list},{"classes","reminders"})
        worker.tick(self.db,instance,datetime.now(UTC))
        self.assertEqual(self.send.call_count,2)
        room.update({"members":[]})
        room.collection("campusEvents").document("more").set(row)
        self.assertEqual(len(self.client.get("/api/alerts").json()["items"]),1)
        time.sleep(.2)
        worker.tick(self.db,instance,datetime.now(UTC))
        self.assertEqual(self.send.call_count,2)

    def test_verified_email_delivery_and_revocation(self):
        from services import email_alerts as mail
        from types import SimpleNamespace
        self.app.dependency_overrides[authenticate]=lambda:self.actor
        url="/api/alerts/email"
        cfg=dict(host="smtp.example.org",port=465,user="app",password="fake",
                 sender="app@example.org",origin="https://example.org")
        self.enterContext(patch.object(mail,"config",return_value=cfg))
        self.enterContext(patch.object(mail.auth,"get_user",return_value=SimpleNamespace(
            disabled=False,email_verified=True,email="anna@example.org")))
        smtp=self.enterContext(patch.object(mail.smtplib,"SMTP_SSL")).return_value.__enter__.return_value
        self.actor=Principal("anna","student","Anna")
        body={"topics":["messages","external","classes","reminders"]}
        self.assertEqual(self.client.put(url,json=body).status_code,403)
        self.actor=Principal("anna","student","Anna",verified=True,email="anna@example.org")
        self.assertEqual(self.client.put(url,json=body).status_code,200)
        self.assertEqual(self.client.post(url+"/test").status_code,200)
        self.assertEqual(self.client.post(url+"/test").status_code,429)
        self.assertEqual(smtp.send_message.call_args.kwargs["to_addrs"],["anna@example.org"])
        now=datetime.now(UTC)
        room=self.db.document("classrooms/ABCDE")
        room.set({"owner":"mentor","members":["anna"],"name":"Test"})
        self.db.document("users/anna/messages/test").set({"sentAt":now,"classCode":"ABCDE",
            "fromId":"mentor","fromName":"Mentor Test","text":"confidential body"})
        worker=push.PushWorker()
        self.addCleanup(lambda:[worker.discard(k) for k in list(worker.watches)])
        for _ in range(40):
            worker.tick(self.db,push.public_key(),datetime.now(UTC))
            if smtp.send_message.call_count==2: break
            time.sleep(.1)
        self.assertEqual(smtp.send_message.call_count,2)
        msg=smtp.send_message.call_args.args[0]
        self.assertIn("Mentor Test",msg.get_content())
        self.assertNotIn("confidential body",msg.get_content())
        worker.tick(self.db,push.public_key(),datetime.now(UTC))
        self.assertEqual(smtp.send_message.call_count,2)
        self.assertEqual(self.client.put(url,json={"topics":[]}).status_code,200)
        self.assertFalse(mail.preferences("anna").get().exists)

    def test_daily_digest_and_mentor_posts(self):
        from services import email_alerts as mail
        self.app.dependency_overrides[authenticate]=lambda:self.actor
        due=datetime.now(UTC).replace(hour=17,minute=45,second=0,microsecond=0)+timedelta(days=1)
        body={"topics":["tasks","classes"],"taskMinute":23*60+15,"taskOffset":330}
        self.assertEqual(self.client.put("/api/alerts/email",json=body).status_code,200)
        ref=mail.preferences("anna")
        doc=ref.get()
        day=due.date().isoformat()
        self.assertEqual(mail.due_day(doc.to_dict(),due),day)
        self.assertIsNone(mail.due_day(doc.to_dict(),due-timedelta(seconds=1)))
        self.assertIsNone(mail.due_day(doc.to_dict(),due+timedelta(minutes=31)))
        plan=self.db.document("students/anna/dayPlans/"+day)
        plan.set({"tasks":["SQL","Python","SQL"],"completed":["Python"]})
        worker=push.PushWorker()
        with patch.object(mail,"send",return_value=True) as send:
            worker.task_digest(self.db,doc,due)
            worker.task_digest(self.db,doc,due)
            send.assert_called_once_with("anna","tasks",[{"title":"SQL"}])
            self.assertEqual(ref.get().get("taskDay"),day)
            tomorrow=(due+timedelta(days=1)).date().isoformat()
            self.db.document("students/anna/dayPlans/"+tomorrow).set({"tasks":["Done"],"completed":["Done"]})
            worker.task_digest(self.db,ref.get(),due+timedelta(days=1))
            send.assert_called_once()
            room=self.db.document("classrooms/ABCDE")
            room.set({"name":"Class A","members":["anna"],"owner":"mentor","second":"assistant"})
            now=datetime.now(UTC)
            row=dict(active=True,url="https://example.org/event",kind="Workshop",title="Python workshop",
                     date=tomorrow,createdBy="assistant")
            room.collection("campusEvents").document("event").set(row)
            listing=push.class_listing(room.collection("campusEvents").document("event").get(),"ABCDE",now)
            worker.notify(self.db,ref.get(),"classes",[listing])
            self.assertEqual(send.call_args.args[:2],("anna","classes"))
            self.assertEqual(send.call_args.args[2][0]["className"],"Class A")
            room.update({"members":[]})
            room.collection("drives").document("job").set(dict(active=True,sourceUrl="https://example.org/job",
                createdBy="mentor",role="Developer",company="Example",deadline=tomorrow))
            job=push.class_listing(room.collection("drives").document("job").get(),"ABCDE",now)
            worker.notify(self.db,ref.get(),"classes",[job])
            self.assertEqual(send.call_count,2)
