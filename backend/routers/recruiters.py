from fastapi import APIRouter, HTTPException
from typing import Dict, Any, List
from services.firebase_service import db_service
from schemas.recruiter import RecruiterMatchRequest, RecruiterMatchResponse, CandidateMatch

router = APIRouter(prefix="/api/recruiters", tags=["Recruiters"])

@router.post("/{recruiter_id}/match-students", response_model=RecruiterMatchResponse)
def match_candidates_for_recruiter(recruiter_id: str, req: RecruiterMatchRequest):
    """Legacy API for skill overlap. Campus drive filters are in OpportunityMatch."""
    skills = {v.strip().casefold(): v.strip() for v in req.required_skills if v.strip()}
    if not skills:
        raise HTTPException(422, "List the required skills to compare.")
    cutoff = 60 if req.min_match_score is None else req.min_match_score
    if not 0 <= cutoff <= 100:
        raise HTTPException(422, "Use a cutoff between 0 and 100.")
    candidates = []
    for student in db_service.get_all_students():
        known = {s.strip().casefold() for s in student["skills"]}
        matching = [v for k,v in skills.items() if k in known]
        score = 100 * len(matching) / len(skills)
        if score >= cutoff:
            candidates.append(CandidateMatch(
                student_id=student["id"], student=student["name"],
                department=student.get("department") or "", batch=student.get("batch") or "",
                match_score=round(score), career_readiness=student["career_readiness"],
                matching_skills=matching, skill_gaps=[v for k,v in skills.items() if k not in known],
                cgpa=student.get("cgpa") or None,
            ))

    # Sort candidates by match score descending
    candidates.sort(key=lambda c: c.match_score, reverse=True)

    return RecruiterMatchResponse(candidates=candidates)
