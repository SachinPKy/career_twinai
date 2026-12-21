from fastapi import APIRouter, HTTPException
from firebase_admin import firestore
from datetime import date
from typing import List, Dict, Any
from services.firebase_service import db_service
from services.readiness_service import readiness_service
from services.recommendation_service import recommendation_service
from schemas.student import AddActivityRequest

router = APIRouter(prefix="/api/students", tags=["Students"])

@router.get("/{student_id}", response_model=Dict[str, Any])
def get_student_by_id(student_id: str):
    """Return the complete Student Digital Twin profile."""
    student = db_service.get_student_by_id(student_id)
    if not student:
        raise HTTPException(status_code=404, detail=f"Student with ID '{student_id}' not found.")
    return student

@router.get("/{student_id}/skills", response_model=Dict[str, Any])
def get_student_skills(student_id: str):
    """Return student skills and skill levels."""
    student = db_service.get_student_by_id(student_id)
    if not student:
        raise HTTPException(status_code=404, detail=f"Student with ID '{student_id}' not found.")
    return {
        "student_id": student_id,
        "skills": student.get("skills", []),
        "skill_levels": student.get("skill_levels", {}),
        "skill_gap": student.get("skill_gap", [])
    }

@router.get("/{student_id}/activities", response_model=List[Dict[str, Any]])
def get_student_activities(student_id: str):
    """Return student activities (MOOCs, Workshops, Internships, Projects, Certifications, Hackathons)."""
    student = db_service.get_student_by_id(student_id)
    if not student:
        raise HTTPException(status_code=404, detail=f"Student with ID '{student_id}' not found.")
    return student.get("activities", [])

@router.get("/{student_id}/readiness", response_model=Dict[str, Any])
def get_student_readiness(student_id: str):
    """Return Career Readiness Score, category, breakdown, and missing skills."""
    student = db_service.get_student_by_id(student_id)
    if not student:
        raise HTTPException(status_code=404, detail=f"Student with ID '{student_id}' not found.")
    return readiness_service.calculate_readiness(student)

@router.post("/{student_id}/activities", response_model=Dict[str, Any])
def add_student_activity(student_id: str, req: AddActivityRequest):
    """
    Add a new activity to student profile.
    Automatically recalculates readiness score, skills, and recommendations.
    """
    student = db_service.get_student_by_id(student_id)
    if not student:
        raise HTTPException(status_code=404, detail=f"Student with ID '{student_id}' not found.")

    ref = db_service._db().collection("students").document(student_id)
    activity = ref.collection("activities").document()
    skills = sorted({s.strip() for s in (req.skills_covered or []) if s.strip()})
    try:
        completed = date.fromisoformat(req.date) if req.date else date.today()
    except ValueError as error:
        raise HTTPException(422, "Use YYYY-MM-DD.") from error
    if completed > date.today():
        raise HTTPException(422, "Completion date cannot be in the future.")
    record = {"id": activity.id, "title": req.title, "type": req.type.upper(),
              "completionDate": completed.isoformat(), "skillsEarned": skills}
    batch = db_service._db().batch()
    batch.create(activity, record)
    if skills:
        batch.update(ref, {"skills": firestore.ArrayUnion(skills)})
    batch.commit()
    updated = db_service.get_student_by_id(student_id)
    return {"activity": record, "updated_career_readiness": updated["career_readiness"],
            "status": updated["status"]}


@router.get("/{student_id}/digital-twin", response_model=Dict[str, Any])
def get_digital_twin(student_id: str):
    """
    Return the Digital Twin complete view for student.
    Includes Profile, Academic Progress, Skills, Target Role, Skill Gap, Readiness, Next Best Action.
    """
    student = db_service.get_student_by_id(student_id)
    if not student:
        raise HTTPException(status_code=404, detail=f"Student with ID '{student_id}' not found.")

    readiness = readiness_service.calculate_readiness(student)
    next_action = recommendation_service.get_next_best_action(student)

    return {
        "student": student.get("name"),
        "student_id": student.get("id"),
        "department": student.get("department"),
        "batch": student.get("batch"),
        "current_year": student.get("current_year"),
        "cgpa": student.get("cgpa"),
        "target_industry": student.get("target_industry"),
        "target_role": student.get("target_role"),
        "skills": student.get("skill_levels", {}),
        "skill_gap": student.get("skill_gap", []),
        "career_readiness": readiness["career_readiness_score"],
        "readiness_category": readiness["readiness_category"],
        "score_breakdown": readiness["score_breakdown"],
        "next_best_action": next_action,
        "completed_activities": student.get("activities", []),
        "academic_progress": {
            "current_semester": student.get("current_semester"),
            "cgpa": student.get("cgpa"),
            "status": student.get("status")
        }
    }
