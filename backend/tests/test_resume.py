import io
import os
from pathlib import Path
import unittest
from unittest.mock import patch
import zipfile

from fastapi import HTTPException
from PIL import Image, ImageDraw, ImageFont
from pypdf import PdfReader, PdfWriter
from pypdf.annotations import Link
from services.resume_parser import parse, resume_fields
from services.resume_store import Import,read_resume,save_resume
from services.firebase_service import db_service
from test_portfolio import pdf_resume


SAMPLE="""Anjali Rao
Kochi, Kerala | anjali+test@example.org | +91 98765 43210
github.com/anjali-r | linkedin.com/in/anjali-rao
Professional Summary
Data Analyst focused on dashboards.
Education
Example Engineering College | 2023-2027
Computer Science and Engineering | CGPA: 8.75/10 | Semester 6
Technical Skills
Languages: Python, JavaScript, C++, C#, SQL
Tools: Git, RabbitMQ
Projects
Library Search | Django, Python
• Built a catalogue using SQL.
https://github.com/anjali-r/library
Campus App | Flutter
• Implemented dark mode in Dart.
Work Experience
Data Analyst Intern | Tech Labs | May 2025 – July 2025
• Created Power BI reports.
Certifications
Data Analytics - Coursera | 2025-02-01
Cloud Essentials - AWS
Workshops
3D modelling | Labs | 2 days
Languages
Malayalam, English
Achievements
First prize in a hackathon."""


class ResumeTests(unittest.TestCase):
    def test_sections_and_links(self):
        result=parse(SAMPLE)
        self.assertEqual(result["name"],"Anjali Rao")
        self.assertEqual(result["email"],"anjali+test@example.org")
        self.assertEqual(result["phone"],"+91 98765 43210")
        self.assertEqual(result["linkedin"],"https://www.linkedin.com/in/anjali-rao")
        self.assertEqual(result["github"],"https://github.com/anjali-r")
        self.assertEqual(result["semester"],"6")
        self.assertEqual(result["cgpa"],"8.75")
        self.assertEqual(result["batch"],"2023-2027")
        self.assertEqual(result["role"],"Data Analyst")
        self.assertEqual(result["sections"]["languages"],"Malayalam, English")
        self.assertIn("First prize",result["sections"]["achievements"])
        self.assertIn("RabbitMQ", result["skills"])
        self.assertIn("C++", result["skills"])
        self.assertNotIn("Java", result["skills"])
        self.assertNotIn("GitHub", result["skills"])
        rows=result["entries"]
        self.assertEqual([r["type"] for r in rows],["PROJECT","PROJECT","INTERNSHIP","CERTIFICATION","CERTIFICATION","WORKSHOP"])
        self.assertEqual(rows[0]["workUrl"],"https://github.com/anjali-r/library")
        self.assertIn("SQL",rows[0]["skillsEarned"])
        self.assertEqual(rows[2]["organization"],"Tech Labs")
        self.assertFalse(rows[2]["completionDate"])
        self.assertEqual(rows[3]["completionDate"],"2025-02-01")
        self.assertEqual(rows[-1]["duration"],"2")

    def test_experience_semester_kept_separate_and_ongoing_work_excluded(self):
        from services.readiness_service import ReadinessService
        parsed=parse("Asha Kumar\nInternships\nData Intern | Example | January 2025 - Present\nSemester 4\nCreated SQL views.")
        self.assertFalse(parsed["semester"])
        row,=parsed["entries"]
        self.assertEqual(row["semester"],4)
        self.assertEqual(row["outcome"],"Created SQL views.")
        self.assertEqual(row["skillsEarned"],["SQL"])
        self.assertNotIn("SQL",parsed["declaredSkills"])
        self.assertEqual(ReadinessService.calculate_readiness({"activities":[row]})["career_readiness_score"],0)

    def test_project_stacks_keep_their_own_skills(self):
        result=parse("Asha Kumar\nFrontend Developer and Software Engineer\nProjects\n"
                     "Booking App\nTech Stack: JS, HTML5\nWeather Station\nTechnologies: Django\n"
                     "Certifications\nData Science | Example | 09.08.2024")
        first,second,cert=result["entries"]
        self.assertEqual(result["role"],"Frontend Developer")
        self.assertEqual(first["skillsEarned"],["JavaScript","HTML"])
        self.assertEqual(second["skillsEarned"],["Django"])
        self.assertEqual(cert["completionDate"],"2024-08-09")
        self.assertNotIn("JavaScript", result["declaredSkills"])

    def test_hidden_links(self):
        out=io.BytesIO()
        writer=PdfWriter(clone_from=PdfReader(io.BytesIO(pdf_resume())))
        writer.add_annotation(0,Link(rect=(10,10,90,22),url="https://www.linkedin.com/in/test-user/"))
        writer.write(out)
        self.assertEqual(resume_fields(out.getvalue(),"a.pdf")["linkedin"],"https://www.linkedin.com/in/test-user")
        buf=io.BytesIO()
        with zipfile.ZipFile(buf,"w") as z:
            z.writestr("word/header1.xml",'<header><p><t>Jane Smith</t></p></header>')
            z.writestr("word/document.xml",'<w><p><hyperlink xmlns:r="urn:test" r:id="a"><t>My GitHub</t></hyperlink></p></w>')
            z.writestr("word/_rels/document.xml.rels",'<Relationships><Relationship Id="a" Target="https://github.com/jane"/></Relationships>')
        r=resume_fields(buf.getvalue(),"cv.docx")
        self.assertEqual(r["name"],"Jane Smith")
        self.assertEqual(r["github"],"https://github.com/jane")

    def test_no_guessing(self):
        r=parse("Asha John\nGPA 3.50/4\nProjects\nPython dashboard\nhttps://github.com/another/team")
        self.assertFalse(r["github"])
        self.assertFalse(r["cgpa"])
        self.assertFalse(r["entries"][0]["duration"])
        self.assertFalse(r["entries"][0]["completionDate"])

    @unittest.skipUnless(Path("C:/Windows/Fonts/arial.ttf").exists(),"Windows OCR smoke test")
    def test_scan(self):
        image=Image.new("RGB",(1300,380),"white")
        ImageDraw.Draw(image).multiline_text((30,20),"Anjali Rao\nPython and SQL\nCGPA 8.65",
            font=ImageFont.truetype("C:/Windows/Fonts/arial.ttf",44),fill="black")
        for fmt in ("PNG","PDF"):
            b=io.BytesIO()
            image.save(b,fmt)
            result=resume_fields(b.getvalue(),"resume."+fmt)
            self.assertIn("Python",result["skills"])
            self.assertTrue(result["warnings"])


@unittest.skipUnless(os.environ.get("FIRESTORE_EMULATOR_HOST")=="127.0.0.1:8791","Needs local emulator")
class ResumePersistence(unittest.TestCase):
    def setUp(self):
        from uuid import uuid4
        from google.cloud.firestore import Client
        from google.auth.credentials import AnonymousCredentials
        db=Client(project="demo-ct-"+uuid4().hex[:10],credentials=AnonymousCredentials())
        self.addCleanup(db.close)
        self.enterContext(patch.object(db_service,"_db",return_value=db))
        self.db=db

    def test_api_review_roundtrip(self):
        from fastapi import FastAPI
        from fastapi.testclient import TestClient
        from routers.portfolio import router
        from services.access import authenticate,Principal
        app=FastAPI()
        app.include_router(router)
        url="/api/portfolio/resume"
        with TestClient(app) as client:
            self.assertEqual(client.get(url+"/profile").status_code,401)
            app.dependency_overrides[authenticate]=lambda: Principal("a","student","Anjali")
            upload=client.post(url,files={"file":("sample.txt",SAMPLE.encode(),"text/plain")})
            self.assertEqual(upload.status_code,200,upload.text)
            scan=upload.json()
            self.assertEqual(client.get(url+"/profile").json()["revision"],0)
            profile={k:scan.get(src,"") for k,src in {
                "displayName":"name","phoneNumber":"phone","collegeName":"college","departmentName":"department",
                "batch":"batch","careerPath":"role","githubUrl":"github","linkedinUrl":"linkedin",
                "location":"location","currentGpa":"cgpa","currentSemesterNum":"semester","skills":"skills"}.items()}
            profile["skillProficiencies"]={}
            for item in scan["entries"]:
                item.pop("source")
                item["duration"]=item["duration"] or None
            body={"profile":profile,"sections":dict(scan["sections"],email=scan["email"]),
                  "entries":scan["entries"],"revision":0}
            saved=client.put(url+"/profile",json=body)
            self.assertEqual(saved.status_code,200,saved.text)
            self.assertEqual(saved.json()["saved"],6)
            actual=client.get(url+"/profile").json()
            self.assertEqual(actual["sections"]["email"],scan["email"])
            self.assertEqual(actual["entries"][0]["workUrl"],scan["entries"][0]["workUrl"])
            self.assertNotIn("source",actual["entries"][0])
            student=self.db.document("students/a").get().to_dict()
            self.assertEqual(student["phoneNumber"],scan["phone"])
            self.assertEqual(student["githubUrl"],scan["github"])
            self.assertEqual(student["linkedinUrl"],scan["linkedin"])
            self.assertEqual(student["skills"],scan["skills"])
            app.dependency_overrides[authenticate]=lambda: Principal("b","student","Another user")
            self.assertEqual(client.get(url+"/profile").json()["entries"],[])

    def test_merge_and_isolation(self):
        db=self.db
        for path in ("students/a","users/a"):
            db.document(path).set({"email":"signin@example.org","uid":"a","targetGpa":9})
        db.document("students/a/activities/own").set({"title":"My own activity","type":"PROJECT"})
        profile={"displayName":"Asha","skills":["Python","SQL"],"currentSemesterNum":4,"currentGpa":8,
                 "skillProficiencies":{"SQL":3},"careerPath":"Data Analyst"}
        body={"profile":profile,"revision":0,"sections":{"email":"resume@example.org","summary":"Private details"},
              "entries":[{"title":"An app","type":"PROJECT","skillsEarned":["SQL"]},{"title":"My own activity","type":"PROJECT"}]}
        first=save_resume("a",Import(**body))
        self.assertEqual(first["saved"],1)
        self.assertEqual(first["skipped"],1)
        self.assertEqual(read_resume("b")["entries"],[])
        current=read_resume("a")
        self.assertEqual(current["sections"]["email"],"resume@example.org")
        for path in ("students/a","users/a"):
            row=db.document(path).get().to_dict()
            self.assertEqual(row["email"],"signin@example.org")
            self.assertEqual(row["targetGpa"],9)
            self.assertEqual(row["skill_levels"]["SQL"],60)
            self.assertNotIn("summary",row)
        with self.assertRaises(HTTPException):
            save_resume("a",Import(**body))
        body["revision"]=1
        save_resume("a",Import(**body))
        shared=db_service.get_student_by_id("a")
        self.assertEqual(len(shared["activities"]),2)
        self.assertNotIn("Private details",str(shared))
        body.update(entries=[],revision=2)
        save_resume("a",Import(**body))
        self.assertEqual(len(db_service.get_student_by_id("a")["activities"]),1)
