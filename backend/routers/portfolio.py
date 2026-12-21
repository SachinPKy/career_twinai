"""Owner-only résumé import and private certificate originals."""
from contextlib import contextmanager
import os
from pathlib import Path
import re
import sqlite3

from fastapi import APIRouter, Depends, File, Form, HTTPException, Response, UploadFile

from services.resume_store import Import, read_resume, save_resume
from services.access import Principal, authenticate
from services.student_documents import check_qr, contains_fields, inspect_file, resume_fields

router = APIRouter(prefix="/api/portfolio", tags=["Student portfolio"])


def student(actor: Principal = Depends(authenticate)):
    if actor.role != "student":
        raise HTTPException(403, "Sign in as a student.")
    return actor


@contextmanager
def library():
    folder = Path(os.getenv("CAREERTWIN_VAULT_DIR") or Path(__file__).resolve().parents[2] / "private" / "certificates")
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    db = sqlite3.connect(folder / "originals.sqlite3", timeout=10)
    try:
        with db:
            db.execute("""CREATE TABLE IF NOT EXISTS certificates(
                owner TEXT NOT NULL, id TEXT NOT NULL, title TEXT NOT NULL,
                mime TEXT NOT NULL, content BLOB NOT NULL, link TEXT NOT NULL, report TEXT NOT NULL,
                PRIMARY KEY(owner, id))""")
            yield db
    finally:
        db.close()


def read_file(file, limit):
    data = file.file.read(limit * 1024 * 1024 + 1)
    if not data or len(data) > limit * 1024 * 1024:
        raise HTTPException(413, f"Choose a non-empty file up to {limit} MB.")
    return data


@router.post("/resume")
def import_resume(response: Response, file: UploadFile = File(...), actor: Principal = Depends(student)):
    response.headers["Cache-Control"] = "private, no-store"
    data = read_file(file, 6)
    try:
        return resume_fields(data, file.filename or "")
    except HTTPException:
        raise
    except Exception as error:
        raise HTTPException(422, "Unable to read the résumé. Use an unlocked PDF, DOCX or TXT.") from error


@router.get("/resume/profile")
def reviewed_profile(response: Response, actor: Principal = Depends(student)):
    response.headers["Cache-Control"] = "private, no-store"
    return read_resume(actor.uid)


@router.put("/resume/profile")
def commit_profile(body: Import, actor: Principal = Depends(student)):
    return save_resume(actor.uid, body)


@router.post("/certificates")
def scan(file: UploadFile = File(...), activity: str = Form(...), title: str = Form(...),
         keep: bool = Form(False), actor: Principal = Depends(student)):
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,80}", activity) or not 1 <= len(title.strip()) <= 200:
        raise HTTPException(422, "Check the activity and title.")
    data = read_file(file, 25)
    try:
        mime, codes, text = inspect_file(data)
    except HTTPException:
        raise
    except Exception as error:
        raise HTTPException(422, "Choose an unlocked PDF, PNG or JPEG certificate.") from error
    link, report = check_qr(codes, actor.name, title)
    checks = {"qr_detected": bool(codes), "supported_issuer_link": bool(link)}
    if text.strip():
        fields = contains_fields(text, actor.name, title)
        checks.update(fields)
        report += (" The PDF text also contains the name and title." if all(fields.values())
                   else " Check the PDF details manually. Its text did not match both fields.")
    if keep:
        with library() as db:
            db.execute("BEGIN IMMEDIATE")
            existing = db.execute("SELECT content FROM certificates WHERE owner=? AND id=?",
                                  (actor.uid, activity)).fetchone()
            if existing and existing[0] != data:
                raise HTTPException(409, "Choose another activity for this certificate.")
            used = db.execute("SELECT SUM(length(content)) FROM certificates WHERE owner=?",
                              (actor.uid,)).fetchone()[0] or 0
            if not existing and used + len(data) > 100 * 1024 * 1024:
                raise HTTPException(413, "Your library is full. Remove a file or scan without saving.")
            db.execute("INSERT OR IGNORE INTO certificates VALUES (?,?,?,?,?,?,?)",
                       (actor.uid, activity, title.strip(), mime, data, link, report))
    return {"link": link, "report": report, "saved": keep, "checks": checks}


@router.get("/certificates")
def certificates(actor: Principal = Depends(student)):
    with library() as db:
        rows = db.execute("""SELECT id,title,mime,link,report,length(content) FROM certificates
                             WHERE owner=? ORDER BY rowid DESC""", (actor.uid,))
        return [{"id": key, "title": title, "mime": mime, "link": link, "report": report, "bytes": size}
                for key, title, mime, link, report, size in rows]


@router.get("/certificates/{item}")
def original(item: str, actor: Principal = Depends(student)):
    with library() as db:
        row = db.execute("SELECT mime,content FROM certificates WHERE owner=? AND id=?",
                         (actor.uid, item)).fetchone()
    if not row:
        raise HTTPException(404, "Certificate unavailable.")
    return Response(row[1], media_type=row[0], headers={
        "Cache-Control": "private, no-store", "X-Content-Type-Options": "nosniff",
        "Content-Disposition": "attachment"
    })


@router.delete("/certificates/{item}")
def remove(item: str, actor: Principal = Depends(student)):
    with library() as db:
        db.execute("DELETE FROM certificates WHERE owner=? AND id=?", (actor.uid, item))
    return {"removed": True}
