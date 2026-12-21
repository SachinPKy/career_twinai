"""Local résumé parsing. Surface uncertain values for review, never infer a grade or verification."""
import base64
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import unicodedata
import zipfile
from datetime import datetime, date
from xml.etree import ElementTree as ET
from urllib.parse import unquote

from fastapi import HTTPException
from PIL import Image, ImageOps
from pypdf import PdfReader
import pypdfium2 as pdfium

from services.student_documents import _pdf_lock

CATALOG = json.loads((Path(__file__).resolve().parents[1] / "data/career_knowledge/careers.json").read_text("utf8"))
TERMS = {s.casefold(): s for r in CATALOG for s in r["required_skills"] + r.get("optional_skills", [])}
TERMS.update({s.lower(): s for s in (
    "C++", "C#", "C", "Go", "R", "Java", "React", "Dart", "Flutter", "Firebase", "Django", "FastAPI",
    "MongoDB", "PostgreSQL", "Pandas", "NumPy", "Matplotlib", "Spring Boot", "Kotlin", "Swift", "PHP",
    "TensorFlow", "PyTorch", "MySQL", "Scikit-learn", "SQLite", "Bootstrap", "Express.js", "Tailwind CSS",
    "Excel", "WordPress", "Leadership", "Communication", "Problem solving", "Teamwork", "Power BI")})
TERMS.update({"js": "JavaScript", "react.js": "React", "reactjs": "React", "nodejs": "Node.js",
              "html5": "HTML", "css3": "CSS", "k8s": "Kubernetes", "restful apis":"REST APIs",
    "node js":"Node.js", "dsa":"Data Structures and Algorithms", "scikit learn":"Scikit-learn",
    "powerbi": "Power BI", "postgres": "PostgreSQL", "ml": "Machine Learning",
              "amazon web services": "AWS", "rest api": "REST APIs", "sklearn": "Scikit-learn"})
TOKEN = re.compile(r"(?<![\w+#])(?:" + "|".join(re.escape(t) for t in sorted(TERMS, key=len, reverse=True))
                   + r")(?![\w+#])", re.I)
SECTIONS = {
    "summary": "about|about me|profile|professional profile|personal profile|professional summary|career summary|summary|introduction|overview",
    "objective": "objective|career objective|career goals?|professional objective",
    "education": "education|educational background|educational qualifications?|academic qualifications?|academic background|academic record|academics|education details|qualifications",
    "skills": "skills|technical skills|technical proficiencies|tech stack|core competencies|tools and technologies|technical expertise|skills and tools|skills and technologies|technologies|key skills|competencies|programming skills",
    "PROJECT": "(?:academic |personal |selected |key |major |technical |mini |featured |relevant )?projects?|project experience|project work|academic and personal projects",
    "INTERNSHIP": "internships?|industrial internship|internship experience|internships and training|industrial training",
    "EXPERIENCE": "(?:relevant |work |professional |employment |industry |practical )?experience[s]?|employment history|work history|work experience and internships|experience and internships",
    "CERTIFICATION": "(?:professional |online |technical )?certifications?|certificates?|licenses and certifications|certifications and courses|courses and certifications|certifications and training|credentials",
    "COURSE": "courses?|online courses?|relevant coursework|coursework|moocs?",
    "WORKSHOP": "workshops?(?: and seminars?)?|seminars?",
    "TRAINING": "training|trainings|training programs?",
    "HACKATHON": "hackathons?|coding competitions",
    "achievements": "achievements?|awards?|awards and achievements|honours|honors and awards|accomplishments|academic achievements",
    "languages": "languages known|spoken languages|languages",
    "softSkills": "soft skills|interpersonal skills|strengths|personal skills",
    "other": "publications?|research|volunteering|volunteer experience|positions of responsibility|leadership|extra.?curricular activities|activities|interests|hobbies|additional information|community service|professional memberships|co.?curricular activities",
    "private": "personal details|personal information|references|declaration|contact|contact information|contact details",
}
HEADINGS = [(name, re.compile(r"^(?:" + pattern + r")\s*(?::\s*(.*))?$", re.I)) for name, pattern in SECTIONS.items()]
URL = re.compile(r"(?i)(?:https?://|www\.|(?:github|linkedin)\.com/)[^\s|,<>]+")
MONTH = r"(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)"
DATE = re.compile(rf"\b(?:20\d\d[-/]\d{{1,2}}[-/]\d{{1,2}}|\d{{1,2}}[./-]\d{{1,2}}[./-]20\d\d|(?:\d{{1,2}}(?:st|nd|rd|th)?\s+)?{MONTH}\.?\s+(?:\d{{1,2}},?\s+)?20\d\d|(?:0?[1-9]|1[0-2])/20\d\d|20\d\d|present|ongoing|current)\b", re.I)
DURATION = re.compile(r"\b(\d{1,3}(?:\.\d+)?)\s*[- ]?\s*(hours?|hrs?|days?|weeks?|months?|years?)\b", re.I)
BULLET = re.compile(r"^\s*(?:[•●▪◦‣➢►◆–—*]|-\s+|\d{1,2}[.)]\s+)\s*")
ACTION = re.compile(r"^(?:built|created|designed|deployed|worked|developed|implemented|used|integrated|assisted|analyzed|analysed|collaborated|optimized|led|conducted|managed|improved|maintained|trained|achieved|responsible|wrote|performed|reduced|increased|delivered|learned|supported|contributed|utilized|tested|automated|using|applied|gained)\b",re.I)


def ocr(image):
    """Use the host's OCR engine with a bounded bitmap on stdin."""
    image = ImageOps.exif_transpose(image).convert("RGB")
    image.thumbnail((2400, 2400))
    buf = io.BytesIO()
    image.save(buf, "PNG")
    payload = buf.getvalue()
    if shutil.which("tesseract"):
        cmd = ["tesseract", "stdin", "stdout", "--psm", "3"]
    elif os.name == "nt":
        cmd = ["powershell.exe", "-NoProfile", "-NonInteractive", "-File",
               str(Path(__file__).with_name("resume_ocr.ps1"))]
        payload = base64.b64encode(payload)
    else:
        raise HTTPException(422, "OCR is unavailable on this server. Upload a text PDF, DOCX or TXT.")
    try:
        result = subprocess.run(cmd, input=payload, timeout=12, capture_output=True, check=True,
                                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        return result.stdout.decode("utf8", errors="replace").strip()
    except (OSError, subprocess.SubprocessError) as error:
        raise HTTPException(422, "Could not read a scanned page. Try a clearer image or a text PDF.") from error


def pdf_pages(data, warnings):
    lines, links = [], []
    with _pdf_lock, pdfium.PdfDocument(data) as doc:
        if len(doc) > 12:
            raise HTTPException(422, "Please upload at most 12 pages.")
        for index in range(len(doc)):
            page = doc[index]
            try:
                text = page.get_textpage()
                try:
                    content = text.get_text_bounded()
                finally:
                    text.close()
                if len(re.sub(r"\s+", "", content)) < 18:
                    bitmap = page.render(scale=min(3.2, 2350/max(page.get_size())))
                    try:
                        content = ocr(bitmap.to_pil()) or content
                        warnings.append(f"Page {index+1} used OCR. Check names, dates and numbers." if content else f"Page {index+1} has no readable text.")
                    finally:
                        bitmap.close()
                lines.append(content)
            finally:
                page.close()
    try:
        for page in PdfReader(io.BytesIO(data)).pages:
            for ref in (page.get("/Annots") or []):
                action = ref.get_object().get("/A")
                if action:
                    uri = str(action.get_object().get("/URI", ""))
                    if uri.lower().startswith(("https://", "http://", "mailto:", "tel:")):
                        links.append(uri)
    except Exception:
        warnings.append("Some embedded PDF links could not be read. Check your profile links.")
    return "\n".join(lines), links


def docx_text(data):
    lines, links = [], []
    with zipfile.ZipFile(io.BytesIO(data)) as doc:
        budget = 6_000_000

        def xml(path):
            nonlocal budget
            info = doc.getinfo(path)
            budget -= info.file_size
            if budget < 0:
                raise ValueError("Document too large")
            raw = doc.read(info)
            if b"<!DOCTYPE" in raw.replace(b"\x00", b"").upper():
                raise ValueError("Unsupported XML")
            return ET.fromstring(raw)

        paths = [n for n in doc.namelist() if re.fullmatch(r"word/(?:header|footer)\d+\.xml", n)]
        for path in sorted([*paths, "word/document.xml"], key=lambda x: 0 if "header" in x else 2 if "footer" in x else 1):
            rel = "word/_rels/" + path.split("/")[-1] + ".rels"
            targets = {}
            if rel in doc.namelist():
                for node in xml(rel):
                    target = node.get("Target","")
                    if target.lower().startswith(("https://","http://","tel:","mailto:")):
                        targets[node.get("Id")] = target
            for paragraph in xml(path).iterfind(".//{*}p"):
                parts = []
                for node in paragraph.iter():
                    tag = node.tag.split("}")[-1]
                    if tag == "t":
                        parts.append(node.text or "")
                    elif tag in ("br","cr","tab"):
                        parts.append(" | " if tag == "tab" else "\n")
                    elif tag == "hyperlink":
                        key = next((v for k,v in node.attrib.items() if k.endswith("}id")), None)
                        if key in targets:
                            links.append(targets[key])
                lines.append("".join(parts))
    return "\n".join(lines), links


def unique(values):
    result = {}
    for value in values:
        if value.strip():
            result.setdefault(value.strip().casefold(), value.strip())
    return list(result.values())


def skills(text, explicit=False):
    text = URL.sub("",text)
    text = re.sub(r"[\w.+-]+@[\w.-]+", "", text)
    found = [TERMS[m[0].lower()] for m in TOKEN.finditer(text)
             if m[0].lower() in TERMS and (m[0].lower() not in ("c","go","r") or m[0] in ("C","Go","R"))]
    if explicit:
        for line in text.splitlines():
            for part in re.split(r"[,;|•●]+|\s+/\s+",line.split(":",1)[-1]):
                s = BULLET.sub("",part).strip(" -\t.")
                if (1 < len(s) <= 46 and len(s.split()) <= 5 and not TOKEN.search(s)
                        and re.search(r"[^\W\d_]",s) and not s.endswith(":")):
                    found.append(s)
    return unique(found)


def iso_date(raw):
    raw = re.sub(r"(?<=\d)\.(?=\d)", "-",raw)
    raw = re.sub(r"(?<=\d)(?:st|nd|rd|th)\b|[.,]", "",raw,flags=re.I).replace("/", "-")
    for fmt in ("%Y-%m-%d","%d-%m-%Y","%d %B %Y","%d %b %Y","%B %d %Y","%b %d %Y"):
        try:
            parsed = datetime.strptime(raw,fmt).date()
            return parsed.isoformat() if parsed <= date.today() else ""
        except ValueError:
            pass
    return ""


def split_records(kind, lines):
    """Keep bullets and wrapped descriptions with their heading."""
    group=[]
    short = kind in ("COURSE","CERTIFICATION","WORKSHOP","TRAINING","HACKATHON")
    for raw in lines:
        line = BULLET.sub("",raw).strip()
        if not line:
            continue
        metadata = re.match(r"^(?:tech(?:nologies)?(?: stack)?|skills?|tools?|stack|description|outcome|project link|link|repository|github|live demo|duration|issuer|issued|credential|certificate id|company|organization|organisation|provider|location|date|completed|valid|role|sem(?:ester)?|responsibilities)\b\s*[:\-]?",line,re.I)
        date_only = DATE.match(line) or DURATION.match(line)
        link = URL.match(line)
        detail = ACTION.match(line)
        new = False
        if group and not (metadata or link or date_only or detail):
            if short:
                new = True
            elif kind=="PROJECT":
                new = bool(re.match(r"^project\s*(?:\d+)?\s*:",line,re.I) or
                           (len(line)<125 and not line.endswith(".") and
                            (not BULLET.match(raw) or re.search(r"\s[|:–—-]\s|:\s+",line) or
                             (len(line.split())<=6 and line.istitle()))))
            else:
                new=bool(re.search(r"\b(intern(?:ship)?|developer|analyst|engineer|manager|assistant|trainee|designer|consultant|fellow|associate)\b",line,re.I)
                         and re.search(r"\b(intern(?:ship)?|developer|analyst|engineer|manager|assistant|trainee|designer|consultant|fellow|associate)\b",group[0],re.I)
                         or (len(group)>1 and not BULLET.match(raw) and
                             (DATE.search(line) or ' | ' in line or ACTION.match(group[-1]))))
        if new:
            yield group
            group=[]
        group.append(line)
    if group:
        yield group


def semester_number(text):
    match = re.search(r"\bsem(?:ester)?\s*[:\-]?\s*([1-8])\b|\b([1-8])(?:st|nd|rd|th)?\s+sem(?:ester)?\b",text,re.I)
    return (match[1] or match[2]) if match else ""


def entry(kind, lines):
    raw = "\n".join(lines)
    first = re.sub(r"^(?:project|internship|certification|course|workshop)\s*\d*\s*:\s*", "",lines[0],flags=re.I)
    if kind=="EXPERIENCE" and re.search(r"\bintern(?:ship)?\b",first,re.I):
        kind="INTERNSHIP"
    dates = DATE.findall(URL.sub("",raw))
    date_text = " – ".join(dates[:2])
    duration = DURATION.search(raw)
    unit = duration[2].lower().rstrip("s") if duration else ""
    if unit=="hr":
        unit="hour"
    link = URL.search(raw)
    url = link[0].rstrip(".)]") if link else ""
    if url and not url.lower().startswith(("https://","http://")):
        url = "https://"+url
    fields = re.split(r"\s+(?:at|@|by|[-–—|])\s+|\s*\|\s*|,\s+(?=[A-Z])",first,flags=re.I)
    title = fields[0].strip()
    org = ""
    detail=[]
    def metadata_only(value):
        without_dates = DATE.sub("", DURATION.sub("", value))
        return not re.sub(r"\b(?:to|from|duration|date|completed|sem(?:ester)?\s*[:\-]?\s*[1-8])\b|[\s.:|(),–—-]", "", without_dates, flags=re.I)
    if kind=="PROJECT":
        parts = re.split(r":\s+",title,maxsplit=1)
        title = parts[0].strip()
        if len(parts)>1:
            detail.append(parts[1])
    else:
        for candidate in fields[1:]:
            if not metadata_only(candidate) and not URL.match(candidate):
                org=candidate.strip()
                break
    extras = [f for f in fields[1:] if f!=org and not metadata_only(f) and not URL.fullmatch(f)]
    if extras:
        detail.append(", ".join(extras))
    for i,line in enumerate(lines[1:]):
        label = re.match(r"(?:company|organi[sz]ation|issuer|provider)\s*:\s*(.+)",line,re.I)
        if label:
            org=label[1]
        elif (not org and i==0 and kind in ("INTERNSHIP","EXPERIENCE")
              and len(line)<100 and not metadata_only(line) and not (ACTION.match(line) or URL.match(line) or DATE.match(line) or DURATION.match(line))
              and not re.match(r"(?:tech|skills|description|duration|tools|stack|role)\b",line,re.I)):
            org = re.split(r"\s+[|–—-]\s+",line)[0]
        elif line!=url and not metadata_only(line):
            detail.append(line)
    return {"type":kind,"title":title or first,"organization":org,
            "outcome":"\n".join(detail),"workUrl":url,"skillsEarned":skills(raw),
            "semester":int(semester_number(raw) or 0) or None,
            "dateLabel":date_text,"startDate":iso_date(dates[0]) if len(dates)>1 else "",
            "completionDate":iso_date(dates[min(len(dates),2)-1]) if dates else "",
            "duration":duration[1] if duration else "", "durationUnit":unit+"s" if unit else "",
            "source":raw}


def parse(text, links=(), warnings=None):
    warnings = list(warnings or [])
    text=unicodedata.normalize("NFKC",text).replace("\u200b","").replace("\u00ad","")
    if len(text)>120000 or len(links)>500:
        raise HTTPException(422,"This résumé is too long. Split it into smaller documents.")
    lines=[re.sub(r"[ \t]+"," ",line.strip()) for line in text.splitlines() if line.strip()]
    text="\n".join(lines)
    if len(text)<12:
        raise HTTPException(422,"No readable résumé text found. Try a clearer image, text PDF, DOCX or TXT.")
    sections={"intro":[]}
    active="intro"
    for line in lines:
        label=re.sub(r"^[#•\s]+|[\s:–—-]+$","",line)
        if re.fullmatch(r"(?:[A-Z]\s+){3,}[A-Z]",label):
            label=label.replace(" ","")
        heading=label.split(":",1)[0].replace("&","and").strip()
        # An inline stack belongs to the current project, even between project titles.
        if (active.isupper() and sections[active] and ":" in label
                and heading.casefold() in {"tech stack","tools","technologies","technologies used","skills used"}):
            sections[active].append(line)
            continue
        for name,pattern in HEADINGS:
            if len(heading)<=55 and pattern.fullmatch(heading):
                if name=="languages" and ":" in label and skills(label.split(":",1)[1]):
                    name="skills"
                active=name
                sections.setdefault(active,[])
                if name=="other":
                    sections[active].append(heading)
                if ":" in label and label.split(":",1)[1].strip():
                    sections[active].append(label.split(":",1)[1].strip())
                break
        else:
            sections[active].append(line)
    def block(key):
        return "\n".join(sections.get(key,[]))
    def first(pattern,scope):
        match=re.search(pattern,scope,re.I|re.M)
        return match[1].strip(" \t|,;:-") if match else ""
    intro=block("intro")+"\n"+block("private")
    extra="\n".join(unquote(s) for s in links)
    contact=intro+"\n"+extra+"\n"+text
    edu=block("education") or text
    name=first(r"^(?:full )?name\s*:\s*([^\n|]+)",intro)
    if not name:
        for line in sections["intro"][:4]:
            label=re.split(r"\s*[|•]\s*",line)[0].strip()
            if (1<=len(label.split())<=6 and re.fullmatch(r"[^\W\d_][^\d_@:/|,()]{1,72}",label)
                and not re.search(r"\b(resume|résumé|cv|curriculum|profile|college|university|institute|engineer|intern|student|graduate|developer|analyst|designer|linkedin|github|contact|career|portfolio)\b",label,re.I)):
                name=label
                break
    phone=first(r"(?<![\d/])((?:\+?\s*91[ .()-]*)?(?:[6-9](?:[ .()-]*\d){9}))(?!\d)",contact)
    if not phone:
        phone=first(r"(?:\b(?:tel|mobile|phone|contact)\s*[:. -]*|(?=\+))(\+?\d[\d .()-]{7,21}\d)\b",contact)
    email=first(r"([\w.+-]+@[\w.-]+\.[A-Za-z]{2,})",contact)
    location=first(r"^(?:location|address|based in|city)\s*[:\-]\s*([^\n|•]{2,100})",intro)
    if not location:
        location=first(r"(?:^|[|•])\s*([A-Za-z .'-]{2,35},\s*[A-Za-z .'-]{2,30}(?:,\s*[A-Za-z .'-]{2,24})?)\s*(?:$|[|•])",intro)
    github=first(r"(?<![\w.-])(?:https?://)?(?:www\.)?github\.com/([\w-]+)/*(?=$|[? \t|•,)\]])",contact)
    linkedin=first(r"(?<![\w.-])(?:https?://)?(?:(?:www|[a-z]{2})\.)?linkedin\.com/in/([\w%-]+)",contact)
    college=first(r"^(?:.*?\s\|\s)?([^|\n]{0,80}\b(?:college|institute|university|polytechnic|iit|nit)\b[^|\n]{0,65})",edu)
    college=re.split(r"\s+[-–—]\s+(?=\d)|\s+20\d\d|\s+CGPA\b",college,flags=re.I)[0].strip()
    department=first(r"\b((?:computer science|information technology|electronics|mechanical|electrical|civil|artificial intelligence|data science|computer applications|computer engineering|CSE|ECE|EEE|BCA|MCA)\b[^,|\n\d]{0,58})",edu)
    department=re.split(r"\s+(?:cgpa|semester|sgpa)\b",department,flags=re.I)[0].strip(" -–—")
    batch=first(r"\b(20\d{2}\s*(?:[-–—]|to)\s*20\d{2})\b",edu)
    cgpa=first(r"\b(?:cgpa|cumulative gpa|gpa)\s*[:=\-]?\s*(10(?:\.0+)?|[1-9](?:\.\d+)?)\b",text)
    if re.search(r"(?:cgpa|gpa)\s*[:=-]?\s*\d(?:\.\d+)?\s*/\s*4\b",text,re.I):
        cgpa=""
        warnings.append("A four-point GPA was found. The profile uses a ten-point scale. Enter a converted value only if supplied by your institution.")
    semester=semester_number(intro+"\n"+block("education"))
    goals = "\n".join((intro, block("objective"), block("summary")))
    def target_position(role):
        match = re.search(r"\b" + re.escape(role["title"]) + r"\b",goals,re.I)
        return match.start() if match else len(goals)
    role = next((r["title"] for r in sorted(CATALOG,key=target_position) if target_position(r)<len(goals)), "")
    records=[entry(kind,group) for kind,rows in sections.items() if kind.isupper()
             for group in split_records(kind,rows)]
    explicit=block("skills")
    spoken=[]
    for line in sections.get("languages",[]):
        if skills(line):
            explicit+="\n"+line
        else:
            spoken.append(line)
    sections["languages"]=spoken
    declared=unique(skills(explicit,True)+skills(block("summary")))
    skillset=unique(declared+[s for r in records for s in r["skillsEarned"]])
    if not skillset:
        declared=skillset=skills(text)
    extras={key:block(key) for key in ("summary","objective","education","languages","softSkills","achievements","other")}
    extras["links"]="\n".join(unique(u.rstrip(".)]") for u in URL.findall(intro+"\n"+extra)
        if not re.search(r"(?:linkedin\.com/in/|github\.com/[\w-]+/?$)",u,re.I)))
    if not records:
        warnings.append("No separate experience entries detected. Check the source text and add any missing items.")
    return {"text":text,"warnings":warnings,"name":name,"email":email,"phone":phone,
            "github":("https://github.com/"+github) if github else "",
            "linkedin":("https://www.linkedin.com/in/"+linkedin) if linkedin else "",
            "location":location,"college":college,"department":department,"cgpa":cgpa,"batch":batch,
            "semester":semester,"role":role,"skills":skillset,"declaredSkills":declared,"entries":records,"sections":extras}


def resume_fields(data, filename):
    links, warnings=[],[]
    if data.startswith(b"%PDF-"):
        text,links=pdf_pages(data,warnings)
    elif data.startswith((b"\x89PNG", b"\xff\xd8\xff")):
        with Image.open(io.BytesIO(data),formats=["PNG","JPEG"]) as image:
            if image.width*image.height>20_000_000:
                raise HTTPException(422,"Choose an image up to 20 megapixels.")
            text=ocr(image)
        warnings.append("Text read with OCR. Double-check names, dates, links and numbers.")
    elif filename.lower().endswith(".docx"):
        text,links=docx_text(data)
    elif filename.lower().endswith(".txt"):
        text=data.decode("utf-8-sig")
    else:
        raise HTTPException(422,"Choose a PDF, DOCX, PNG, JPEG or plain text résumé.")
    return parse(text,links,warnings)
