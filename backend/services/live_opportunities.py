"""Public feeds. Only configured sources are fetched. Student data never goes to them."""
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import date, datetime, timedelta, timezone
from hashlib import sha256
import ipaddress
import json
import os
from pathlib import Path
import re
from threading import Lock
from urllib.parse import urlsplit

import requests

IST = timezone(timedelta(hours=5, minutes=30))
UTC = timezone.utc
STATE_DIR = Path(os.getenv("CAREERTWIN_ALERT_DIR") or Path(__file__).resolve().parents[2] / "private" / "alerts")
SOURCES = {
    "Enterpret": "https://boards-api.greenhouse.io/v1/boards/enterpret/jobs",
    "CloudSEK": "https://boards-api.greenhouse.io/v1/boards/cloudsek/jobs",
    "Groww": "https://boards-api.greenhouse.io/v1/boards/groww/jobs",
    "The Carpentries": "https://feeds.carpentries.org/all_upcoming_workshops.json",
    "GTM Hackathons": "https://gtmhackathons.com/api/events",
}
INTERNSHIP = re.compile(r"\b(?:interns?|internships?|trainee|apprentice)\b", re.I)
INDIA = re.compile(r"\b(?:india|bangalore|bengaluru|kochi|chennai|gurugram|hyderabad|delhi|mumbai|pune|noida|kerala)\b", re.I)


def safe_url(link):
    if not isinstance(link, str) or len(link) > 1500 or re.search(r"[\s\\\x00-\x1f]", link):
        return False
    try:
        url = urlsplit(link)
        host = url.hostname or ""
        if (url.scheme != "https" or url.username is not None or url.port not in (None,443)
                or "." not in host or not re.fullmatch(r"[a-z0-9.-]+\.[a-z]{2,}", host)
                or host.endswith((".local", ".internal", ".localhost"))):
            return False
        try:
            ipaddress.ip_address(host)
            return False
        except ValueError:
            return True
    except ValueError:
        return False


def active(row, now):
    if row.get("until"):
        return datetime.fromisoformat(row["until"]) > now
    return not row.get("date") or date.fromisoformat(row["date"]) >= now.astimezone(IST).date()


def parse(source, data, now):
    workshop = source == "The Carpentries"
    contest = source == "GTM Hackathons"
    raw = data if workshop else data["events" if contest else "jobs"]
    if not isinstance(raw, list):
        raise ValueError("Unexpected feed format")
    listings = {}
    for obj in raw:
        try:
            when, until, label = "", "", ""
            if workshop:
                if obj["country"] != "IN":
                    continue
                kind = "Workshop"
                title = obj["curriculum"].replace("-", " ").replace("swc ", "Software Carpentry · ").title()
                company, place = obj["host_name"], obj["venue"]
                link, identifier = obj["url"], obj["slug"]
                when, label = date.fromisoformat(obj["start_date"]).isoformat(), "Starts"
            elif contest:
                if obj["format"] not in ("online","hybrid") and not INDIA.search(obj.get("location") or ""):
                    continue
                deadline = datetime.fromisoformat(obj["deadline"].replace("Z","+00:00"))
                if deadline.tzinfo is None:
                    continue
                kind = "Hackathon"
                title, company = obj["name"], obj["organizer"]
                place = obj.get("location") or obj["format"].title()
                link, identifier = obj["url"], obj["id"]
                until = deadline.astimezone(UTC).isoformat()
                when, label = deadline.astimezone(IST).date().isoformat(), "Deadline"
            else:
                title, place = obj["title"], obj["location"]["name"]
                if not INTERNSHIP.search(title) or not INDIA.search(place):
                    continue
                kind, company = "Internship", source
                link, identifier = obj["absolute_url"], obj["id"]
                if urlsplit(link).hostname not in {"job-boards.greenhouse.io", "boards.greenhouse.io"}:
                    continue
            if not safe_url(link) or not title.strip() or not identifier:
                continue
            key = sha256(f"{source}/{identifier}".encode()).hexdigest()[:28]
            row = dict(id=key, source=source, kind=kind, title=title.strip()[:180],
                       provider=company[:150], place=place[:150], url=link, date=when,
                       dateLabel=label, until=until)
            if active(row,now):
                listings[key] = row
        except (AttributeError, KeyError, TypeError, ValueError):
            continue
    return list(listings.values())


def fetch(source):
    with requests.get(SOURCES[source], timeout=(4, 9), allow_redirects=False, stream=True,
                      headers={"Accept": "application/json", "User-Agent": "CareerTwin student opportunities/1.0"}) as r:
        if r.status_code != 200:
            raise ValueError("Feed unavailable")
        data = bytearray()
        for chunk in r.iter_content(32768):
            data.extend(chunk)
            if len(data) > 4_000_000:
                raise ValueError("Feed too large")
        return json.loads(data)


class PublicFeed:
    def __init__(self, path):
        self.path = path
        self.lock = Lock()
        try:
            self.state = json.loads(path.read_text("utf8"))
            if not isinstance(self.state, dict):
                self.state = {}
        except (OSError, ValueError):
            self.state = {}

    def refresh(self, now, get=fetch):
        with self.lock:
            due = [s for s in SOURCES if self.state.get(s, {}).get("retry",0) <= now.timestamp()]
            if not due:
                return
            state = self.state.copy()
            with ThreadPoolExecutor(max_workers=5) as pool:
                futures = {pool.submit(get,s):s for s in due}
                for future in as_completed(futures):
                    source = futures[future]
                    old = state.get(source,{})
                    try:
                        rows = parse(source, future.result(), now)
                    except (requests.RequestException, KeyError, TypeError, ValueError):
                        state[source] = {**old, "offline":True, "retry":now.timestamp()+900}
                        continue
                    # A feed's first successful snapshot is a baseline, including after an outage.
                    seen = {k:v for k,v in old.get("seen",{}).items() if v > now.timestamp()-86400*90}
                    before = {r["id"]:r["firstSeen"] for r in old.get("rows",[])}
                    for row in rows:
                        key = row["id"]
                        row["firstSeen"] = before.get(key, now.timestamp() if "checked" in old and key not in seen else 0)
                        seen[key] = now.timestamp()
                    state[source] = dict(checked=now.timestamp(), retry=now.timestamp()+3600,
                                         rows=rows, seen=seen, offline=False)
            self.path.parent.mkdir(exist_ok=True, parents=True)
            temp = self.path.with_suffix(f".{os.getpid()}.tmp")
            temp.write_text(json.dumps(state), "utf8")
            temp.replace(self.path)
            self.state = state

    def current(self, now):
        rows, missing = [], []
        state = self.state
        for source in SOURCES:
            info = state.get(source,{})
            if info.get("offline",True) or now.timestamp()-info.get("checked",0) >= 7200:
                missing.append(source)
                continue
            rows.extend({**r, "checked":info["checked"]} for r in info["rows"] if active(r,now))
        rows.sort(key=lambda r: (-r["firstSeen"],r["date"] or "9999",r["title"]))
        return rows, missing


feed = PublicFeed(STATE_DIR / "public.json")
