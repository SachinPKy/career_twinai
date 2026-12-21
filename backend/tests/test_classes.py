"""End-to-end classroom checks. Only runs against the local Firestore emulator."""
import os
from types import SimpleNamespace
import unittest
from unittest.mock import patch
from uuid import uuid4

from fastapi import FastAPI
from fastapi.testclient import TestClient
from google.auth.credentials import AnonymousCredentials
from google.cloud.firestore import Client
from routers import campus, classrooms
from services.access import verified_claims
from services.firebase_service import db_service


@unittest.skipUnless(os.environ.get("FIRESTORE_EMULATOR_HOST") == "127.0.0.1:8791",
                     "Start local Firestore emulator on 8791 first")
class ClassroomTests(unittest.TestCase):
    def setUp(self):
        self.db = Client(project="demo-ct-" + uuid4().hex[:10], credentials=AnonymousCredentials())
        self.addCleanup(self.db.close)
        self.enterContext(patch.object(db_service, "_db", return_value=self.db))
        self.lookup = self.enterContext(patch.object(classrooms.auth, "get_user_by_email",
            return_value=SimpleNamespace(uid="two", email_verified=True, disabled=False, custom_claims={},
                                         display_name="Second", email="two@example.org")))
        app = FastAPI()
        app.include_router(campus.router)
        app.include_router(classrooms.router)
        self.client = TestClient(app)
        self.addCleanup(self.client.close)
        self.assertEqual(self.client.get("/api/classes").status_code, 401)
        app.dependency_overrides[verified_claims] = lambda: self.identity
        for uid in ("one", "two", "other", "student", "stranger"):
            self.login(uid)
            self.assertEqual(self.client.post("/api/campus/account").status_code, 200)

    def login(self, uid, verified=True):
        self.identity = dict(uid=uid, email=uid+"@example.org", email_verified=verified,
                             firebase={"sign_in_provider": "password"}, name=uid.title(), role="tnp")

    def create(self, owner, name):
        self.login(owner)
        r = self.client.post("/api/classes", json={"name": name})
        self.assertEqual(r.status_code, 200, r.text)
        self.assertEqual(r.json()["role"], "Mentor1")
        return r.json()["code"]

    def test_identity_and_privacy(self):
        self.login("new", verified=False)
        self.assertEqual(self.client.post("/api/campus/account").status_code, 200)
        self.assertEqual(self.client.get("/api/classes").status_code, 403)
        self.assertEqual(self.client.post("/api/classes", json={"name": "x"}).status_code, 403)
        self.login("new")
        self.assertEqual(self.client.get("/api/classes").json(), [])
        self.assertEqual(self.client.get("/api/classes/people").json(), [])
        ref = self.db.document("students/new")
        ref.update({"skills": ["SQL"], "role": "tnp", "tempPassword": "removed"})
        self.assertEqual(self.client.post("/api/campus/account").status_code, 200)
        row = ref.get().to_dict()
        self.assertEqual(row["skills"], ["SQL"])
        self.assertNotIn("role", row)
        self.assertNotIn("tempPassword", row)
        self.assertEqual(self.client.post("/api/classes/join", json={"code":"ABCDEF2345","role":"Mentor2"}).status_code, 422)

    def test_combined_roster_and_revocation(self):
        a = self.create("one", "Machine learning")
        b = self.create("other", "Cloud")
        for code, owner in ((a,"one"),(b,"other")):
            self.login("student")
            preview = self.client.post("/api/classes/join",json={"code":code.lower()}).json()
            self.assertIsNone(preview["role"])
            self.assertNotIn("members",preview)
            self.assertEqual(preview["count"],0)
            self.assertEqual(self.client.post("/api/classes/join",json={"code":code,"confirm":True}).json()["role"], "Student")
            self.assertEqual(self.client.post("/api/classes/join",json={"code":code,"confirm":True}).status_code,409)
            self.assertEqual(self.client.get("/api/classes/people?code="+code).status_code,403)
            url = f"/api/classes/{code}/mentor2"
            invite = {"email":"two@example.org"}
            self.assertEqual(self.client.post(url,json=invite).status_code,403)
            self.login(owner)
            self.lookup.return_value.email_verified = False
            self.assertEqual(self.client.post(url,json=invite).status_code,400)
            self.lookup.return_value.email_verified = True
            self.assertEqual(self.client.post(url,json=invite).status_code,200)
        self.db.document("students/student").update({"skills":["Python"],"phoneNumber":"private","cgpa":8.5})
        self.db.document("students/student/activities/abc").set({"title":"Course","type":"COURSE","private":"hidden"})
        self.login("two")
        roster = self.client.get("/api/classes/people").json()
        self.assertEqual(len(roster),1)
        self.assertEqual(len(roster[0]["classes"]),2)
        self.assertEqual(roster[0]["skills"],["Python"])
        self.assertNotIn("phoneNumber",roster[0])
        self.assertNotIn("private",roster[0]["activities"][0])
        route = f"/api/classes/{a}"
        record = route+"/members/student"
        self.assertEqual(self.client.get(record).status_code,200)
        self.assertEqual(self.client.delete(record).status_code,403)
        self.assertEqual(self.client.delete(route+"/mentor2").status_code,403)
        self.assertEqual(self.client.post(route+"/messages/stranger",json={"text":"Hi"}).status_code,403)
        self.assertEqual(self.client.post(route+"/messages/student",json={"text":"Hi"}).status_code,200)
        inbox = list(self.db.collection("users/student/messages").stream())
        self.assertEqual(len(inbox),1)
        self.assertEqual(inbox[0].get("fromRole"),"Mentor2")
        self.login("stranger")
        self.assertEqual(self.client.get(record).status_code,403)
        self.assertEqual(self.client.get("/api/classes/people").json(),[])
        self.login("one")
        self.assertEqual(self.client.delete(route+"/mentor2").status_code,200)
        self.login("two")
        self.assertEqual(self.client.get(record).status_code,403)
        self.assertEqual(self.client.post(route+"/messages/student",json={"text":"Hi"}).status_code,403)
        self.assertEqual(len(self.client.get("/api/classes/people").json()[0]["classes"]),1)
        self.login("student")
        self.assertEqual(self.client.delete(f"/api/classes/{b}/members/student").status_code,200)
        self.login("two")
        self.assertEqual(self.client.get("/api/classes/people").json(),[])
        self.login("one")
        self.assertEqual(self.client.delete(record).status_code,200)
        self.assertEqual(self.client.get(record).status_code,403)
