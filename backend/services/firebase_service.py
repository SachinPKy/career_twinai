import os
import json
from pathlib import Path
from typing import List, Dict, Any, Optional

BASE_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = BASE_DIR / "data"

# Memory state cache for Demo Mode updates
_memory_students: Optional[List[Dict[str, Any]]] = None
_memory_opportunities: Optional[List[Dict[str, Any]]] = None

class FirebaseService:
    def __init__(self):
        self.firebase_initialized = False
        self.db = None
        self._init_firebase()

    def _init_firebase(self):
        # Try initializing Firebase if credentials exist
        sa_path = os.getenv("FIREBASE_SERVICE_ACCOUNT_PATH", "serviceAccountKey.json")
        full_sa_path = Path(sa_path) if os.path.isabs(sa_path) else BASE_DIR / sa_path
        if not full_sa_path.exists():
            full_sa_path = BASE_DIR.parent / sa_path

        if full_sa_path.exists():
            try:
                import firebase_admin
                from firebase_admin import credentials, firestore
                if not firebase_admin._apps:
                    cred = credentials.Certificate(str(full_sa_path))
                    firebase_admin.initialize_app(cred)
                self.db = firestore.client()
                self.firebase_initialized = True
                print("Firebase Firestore initialized successfully.")
            except Exception as e:
                print(f"Firebase initialization warning: {e}. Campus access disabled.")
                self.firebase_initialized = False
        else:
            print("No Firebase service account found. Campus access disabled.")

    def _db(self):
        from fastapi import HTTPException
        if not self.firebase_initialized or self.db is None:
            raise HTTPException(503, "Campus records unavailable.")
        return self.db

    def get_student_by_id(self, student_id: str) -> Optional[dict]:
        if not student_id or "/" in student_id:
            return None
        ref = self._db().collection("students").document(student_id)
        doc = ref.get()
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        return self.career_record(student_id, data, ref)

    def career_record(self, student_id, data, ref):
        from services.knowledge_graph_service import knowledge_graph_service
        from services.readiness_service import readiness_service
        # Only this career projection can reach a class mentor.
        fields = ("name", "displayName", "email", "department", "college", "collegeCode",
                  "collegeName", "batch", "current_year", "current_semester", "target_role",
                  "target_industry", "cgpa", "skills", "skill_levels", "skill_gap", "githubUrl",
                  "linkedinUrl")
        student = {k: data[k] for k in fields if k in data}
        for key in ("cgpa","current_semester","current_year"):
            if not isinstance(student.get(key), (int,float)):
                student.pop(key, None)
        for key in ("target_role", "department", "collegeName", "batch", "email", "displayName", "name"):
            if not isinstance(student.get(key), str):
                student.pop(key, None)
        student["id"] = student_id
        student["name"] = student.get("displayName") or student.get("name") or "Student"
        student["skills"] = [s for s in (student.get("skills") or []) if isinstance(s, str)]
        student["skill_gap"] = []
        if not isinstance(student.get("skill_levels"), dict):
            student["skill_levels"] = {}
        student["skill_levels"] = {k:v for k,v in student["skill_levels"].items()
                                   if isinstance(v, (int,float)) and 0 < v <= 100}
        activities = {str(a.get("id") or i): a for i, a in enumerate(data.get("activities") or [])
                      if isinstance(a, dict)}
        for item in ref.collection("activities").stream():
            activities[item.id] = item.to_dict() or {}
        activity_fields = ("id", "type", "title", "organization", "duration", "durationUnit",
                           "startDate", "completionDate", "date", "dateLabel", "source", "semester", "skillsEarned",
                           "certificateStatus", "certificateScreened", "outcome", "workUrl")
        student["activities"] = [{k: a[k] for k in activity_fields if k in a}
                                 for a in activities.values()]
        graph = knowledge_graph_service.graph
        target = str(student.get("target_role") or "").strip().casefold()
        role = next((n for n, d in graph.nodes(data=True)
                     if d.get("type") == "CAREER" and n.casefold() == target), None)
        if role:
            from services.resume_parser import TERMS
            def key(skill):
                name = " ".join(skill.split()).casefold()
                return TERMS.get(name, name).casefold()
            known = {key(s) for s in student["skills"]}
            student["skill_gap"] = [s for s in graph.successors(role) if key(s) not in known]
        score = readiness_service.calculate_readiness(student)
        student.update(career_readiness=score["career_readiness_score"], status=score["readiness_category"])
        return student

    def get_all_opportunities(self) -> List[Dict[str, Any]]:
        global _memory_opportunities
        if _memory_opportunities is None:
            file_path = DATA_DIR / "demo_opportunities.json"
            if file_path.exists():
                with open(file_path, "r", encoding="utf-8") as f:
                    _memory_opportunities = json.load(f)
            else:
                _memory_opportunities = []
        return _memory_opportunities

db_service = FirebaseService()
