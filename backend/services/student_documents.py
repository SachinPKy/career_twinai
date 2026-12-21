"""Local, bounded document processing. No uploaded résumé is sent to a model."""
import io
import re
import threading
from urllib.parse import urlsplit
import html

import pypdfium2 as pdfium
import requests
import zxingcpp
from PIL import Image
from fastapi import HTTPException

# PDFium requires serialized access across request workers in this process.
_pdf_lock = threading.Lock()


def pdf_content(data: bytes, *, scan=False):
    text, codes = [], set()
    with _pdf_lock, pdfium.PdfDocument(data) as document:
        if len(document) > 12:
            raise HTTPException(422, "Please upload at most 12 pages.")
        for index in range(len(document)):
            page = document[index]
            try:
                if scan:
                    scale = min(3, 2200 / max(page.get_size()))
                    bitmap = page.render(scale=scale)
                    try:
                        codes.update(decode_qr(bitmap.to_pil()))
                    finally:
                        bitmap.close()
                text_page = page.get_textpage()
                try:
                    text.append(text_page.get_text_bounded()[:30000])
                finally:
                    text_page.close()
            finally:
                page.close()
    return "\n".join(text), codes


def resume_fields(data, filename):
    from services.resume_parser import resume_fields as extract
    return extract(data, filename)


def decode_qr(image):
    return {code.text.strip() for code in zxingcpp.read_barcodes(
        image, formats=zxingcpp.BarcodeFormat.QRCode) if code.valid and code.text}


def inspect_file(data: bytes):
    if data.startswith(b"%PDF-"):
        text, codes = pdf_content(data, scan=True)
        return "application/pdf", codes, text
    with Image.open(io.BytesIO(data), formats=["PNG", "JPEG"]) as image:
        if image.width * image.height > 20000000:
            raise HTTPException(422, "Choose a smaller image (up to 20 megapixels).")
        mime = Image.MIME[image.format]
        image.thumbnail((2600, 2600))
        return mime, decode_qr(image.convert("RGB")), ""


def contains_fields(text, student_name, title):
    def normalize(value):
        return " ".join(value.casefold().split())

    text, name, course = map(normalize, (text, student_name, title))
    def present(value):
        return re.search(r"(?<!\w)" + re.escape(value) + r"(?!\w)", text) is not None

    return {
        "candidate_name_match": name != "student" and len(name) >= 4 and present(name),
        "course_name_match": len(course) >= 3 and present(course),
    }


def issuer_link(value):
    """Only permit fixed issuer origins and known credential paths, never arbitrary QR URLs."""
    try:
        url = urlsplit(value)
    except ValueError:
        return ""
    if url.scheme != "https" or url.fragment or len(value) > 800:
        return ""
    if url.netloc in {"www.coursera.org", "coursera.org"} and not url.query:
        if re.fullmatch(r"/verify/(?:professional-cert/|specialization/)?[A-Za-z0-9_-]{5,100}/?", url.path):
            return "https://www.coursera.org" + url.path
    if url.netloc in {"www.credly.com", "credly.com"} and not url.query:
        if re.fullmatch(r"/badges/[0-9a-fA-F-]{36}(?:/public_url)?/?", url.path):
            return "https://www.credly.com" + url.path
    if url.netloc in {"nptel.ac.in", "archive.nptel.ac.in", "internalapp.nptel.ac.in"}:
        if re.fullmatch(r"/(?:noc/)?[Ee]certificate/?", url.path) and re.fullmatch(
                r"q=[a-zA-Z0-9_=%+.-]{6,500}", url.query):
            return value
    return ""


def check_qr(codes, student_name, title):
    if not codes:
        return "", "No readable QR code found."
    if len(codes) != 1:
        return "", "Multiple QR codes found. Check the credential with the issuer."
    link = issuer_link(next(iter(codes)))
    if not link:
        return "", "QR detected. Its destination is outside the supported issuer pages."
    pending = "Issuer link recognised. Open the record to confirm the name and course."
    try:
        with requests.get(link, allow_redirects=False, stream=True, timeout=(3, 4)) as response:
            if response.status_code in (404, 410):
                return link, "The issuer could not find this credential."
            if response.status_code != 200 or "text/html" not in response.headers.get("Content-Type", ""):
                return link, pending
            chunk = next(response.iter_content(512000), b"").decode("utf-8", "replace")
    except requests.RequestException:
        return link, pending
    visible = re.sub(r"<(script|style)\b[^>]*>.*?</\1>", " ", chunk, flags=re.S | re.I)

    page = html.unescape(re.sub(r"<[^>]+>", " ", visible))
    if all(contains_fields(page, student_name, title).values()):
        return link, "The issuer page contains the student name and course title. Review the full record."
    return link, "Issuer page reached. The name and title could not both be matched automatically."
