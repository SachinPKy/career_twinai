"""Run with python -m unittest discover -s tests from backend. No live student data."""
import io
import os
import tempfile
import unittest
import zipfile
from unittest.mock import patch

import numpy as np
import zxingcpp
from fastapi import FastAPI
from fastapi.testclient import TestClient
from PIL import Image
from pypdf import PdfWriter
from pypdf.generic import DecodedStreamObject, DictionaryObject, NameObject

from routers import campus, portfolio
from services.access import Principal, authenticate
from services.student_documents import check_qr, inspect_file, issuer_link, resume_fields


ISSUER = "https://www.coursera.org/verify/ABCDE123"


def qr_file(value, fmt="PNG"):
    code = zxingcpp.create_barcode(value, zxingcpp.BarcodeFormat.QRCode)
    raster = zxingcpp.write_barcode_to_image(code, scale=5)
    image = Image.fromarray(np.asarray(raster)).convert("RGB")
    buffer = io.BytesIO()
    image.save(buffer, fmt)
    return buffer.getvalue()


def pdf_resume():
    document = PdfWriter()
    page = document.add_blank_page(600, 800)
    font = DictionaryObject({NameObject("/Type"): NameObject("/Font"),
                             NameObject("/Subtype"): NameObject("/Type1"),
                             NameObject("/BaseFont"): NameObject("/Helvetica")})
    page[NameObject('/Resources')] = DictionaryObject({
        NameObject('/Font'): DictionaryObject({NameObject('/F1'): font})
    })
    stream = DecodedStreamObject()
    stream.set_data(b"BT /F1 14 Tf 50 700 Td (Computer Science, Python, C++ CGPA: 8.45) Tj ET")
    page[NameObject("/Contents")] = document._add_object(stream)
    buffer = io.BytesIO()
    document.write(buffer)
    return buffer.getvalue()


class DocumentTest(unittest.TestCase):
    def test_pdf_resume(self):
        fields = resume_fields(pdf_resume(), "resume.pdf")
        self.assertEqual(fields["cgpa"], "8.45")
        self.assertEqual(fields["department"], "Computer Science")
        self.assertIn("C++", fields["text"])

    def test_docx_and_text(self):
        body = "Example Engineering College\nSemester 6\n2023-2027\nhttps://github.com/example"
        archive = io.BytesIO()
        with zipfile.ZipFile(archive, "w") as doc:
            doc.writestr("word/document.xml", '<d xmlns:w="word"><w:p><w:t>' + body +
                         '</w:t></w:p></d>')
        docx = resume_fields(archive.getvalue(), "details.docx")
        self.assertEqual(docx, resume_fields(body.encode(), "details.txt"))
        self.assertEqual(docx["college"], "Example Engineering College")
        self.assertEqual(docx["semester"], "6")
        self.assertEqual(docx["batch"], "2023-2027")

    def test_decode(self):
        for fmt in ("PNG", "JPEG", "PDF"):
            with self.subTest(fmt=fmt):
                self.assertEqual(inspect_file(qr_file(ISSUER, fmt))[1], {ISSUER})

    @patch("services.student_documents.requests.get")
    def test_no_arbitrary_requests(self, fetch):
        for value in ("http://www.coursera.org/verify/ABCDE123", "https://example.org/",
                      ISSUER + "?redirect=other", "https://www.coursera.org.example.com/verify/ABCDE123"):
            self.assertFalse(issuer_link(value))
            self.assertFalse(check_qr({value}, "Test Student", "Python")[0])
        self.assertFalse(check_qr(set(), "Test Student", "Python")[0])
        self.assertFalse(check_qr({ISSUER, "other"}, "Test Student", "Python")[0])
        fetch.assert_not_called()

    @patch("services.student_documents.requests.get")
    def test_limited_issuer_match(self, fetch):
        response = fetch.return_value.__enter__.return_value
        response.status_code = 200
        response.headers = {"Content-Type": "text/html"}
        response.iter_content.side_effect = lambda _: iter([b"<script>New Student</script><p>Test Student</p><b>JavaScript</b>"])
        for name, title in (("Test Student", "Java"), ("New Student", "JavaScript")):
            self.assertIn("could not both", check_qr({ISSUER}, name, title)[1])
        self.assertIn("contains", check_qr({ISSUER}, "Test Student", "JavaScript")[1])
        response.status_code = 404
        self.assertIn("could not find", check_qr({ISSUER}, "Test Student", "JavaScript")[1])
        self.assertFalse(fetch.call_args.kwargs["allow_redirects"])


class PortfolioTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        env = patch.dict(os.environ, {"CAREERTWIN_VAULT_DIR": folder.name})
        env.start()
        self.addCleanup(env.stop)
        app = FastAPI()
        app.include_router(portfolio.router)
        app.include_router(campus.router)
        self.app = app
        self.client = TestClient(app)
        self.addCleanup(self.client.close)
        self.actor = Principal("a", "student", "Test Student")
        self.base = "/api/portfolio/certificates"

    def login(self):
        self.app.dependency_overrides[authenticate] = lambda: self.actor

    def test_permissions(self):
        self.assertEqual(self.client.get(self.base).status_code, 401)
        self.login()
        self.actor = Principal("staff", "faculty", "Staff")
        self.assertEqual(self.client.get(self.base).status_code, 403)
        self.assertEqual(self.client.post("/api/portfolio/resume", files={
            "file": ("test.txt", b"CGPA: 9.5 Python")}).status_code, 403)

    def test_enrollment_rejects_invalid_identities(self):
        for fields in ({"email_verified": False}, {"email": ""}, {"mustChange": True},
                       {"firebase": {"sign_in_provider": "anonymous"}}):
            claims = {"uid": "a", "firebase": {"sign_in_provider": "google.com"},
                      "email_verified": True, "email": "student@example.org", **fields}
            self.app.dependency_overrides[campus.verified_claims] = lambda: claims
            self.assertEqual(self.client.post("/api/campus/account").status_code, 403)

    def test_private_library(self):
        self.login()
        payload = qr_file("https://example.org")
        def upload(keep, data=payload):
            return self.client.post(self.base, files={"file": ("cert.png", data)},
                                    data={"activity": "test", "title": "Python", "keep": keep})
        self.assertEqual(upload(False, b"not a certificate").status_code, 422)
        self.assertFalse(upload(False).json()["saved"])
        self.assertEqual(self.client.get(self.base).json(), [])
        self.assertTrue(upload(True).json()["saved"])
        self.assertTrue(upload(True).json()["saved"])
        self.assertEqual(upload(True, qr_file("other")).status_code, 409)
        self.assertEqual(len(self.client.get(self.base).json()), 1)
        self.actor = Principal("b", "student", "Second")
        self.assertEqual(self.client.get(self.base).json(), [])
        path = self.base + "/test"
        self.assertEqual(self.client.get(path).status_code, 404)
        self.client.delete(path)
        self.actor = Principal("a", "student", "Test Student")
        self.assertEqual(self.client.get(path).content, payload)
        self.client.delete(path)
        self.assertEqual(self.client.get(path).status_code, 404)
