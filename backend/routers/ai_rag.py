from fastapi import Depends
from services.access import authorize, require_owner, Principal
from fastapi import APIRouter, HTTPException
from typing import Dict, Any, List, Optional
from pydantic import BaseModel, Field
from services.rag_engine import rag_engine
from services.knowledge_graph_service import knowledge_graph_service
from services.firebase_service import db_service

from services.langgraph_rag_engine import langgraph_rag_engine

router = APIRouter(prefix="/api/ai", tags=["AI & RAG Engine"])

class RAGChatRequest(BaseModel):
    student_id: str
    message: str = Field(min_length=1, max_length=2000)
    use_advanced_rag: bool = True
    use_langgraph: bool = True

class MatchJobRequest(BaseModel):
    student_id: str
    job_description: str
    required_skills: List[str]

@router.post("/chat", response_model=Dict[str, Any])
def rag_chat(req: RAGChatRequest, actor: Principal = Depends(authorize)):
    if req.student_id != actor.uid:
        raise HTTPException(403, "Chat identity mismatch.")
    student = None
    if actor.role == "student":
        record = db_service.get_student_by_id(actor.uid) or {}
        student = {key: record[key] for key in ("target_role", "skills", "skill_gap") if key in record}
    res = rag_engine.generate_personalized_rag_response(
        user_query=req.message,
        student_twin=student,
        use_advanced_rag=req.use_advanced_rag,
        use_langgraph=req.use_langgraph
    )
    return res

@router.get("/langgraph-info", response_model=Dict[str, Any])
def get_langgraph_info():
    """Returns state schema, node topology, and DAG metadata for LangGraph RAG Engine."""
    return langgraph_rag_engine.get_graph_topology()

@router.get("/knowledge-graph", response_model=Dict[str, Any])
def get_knowledge_graph():
    return knowledge_graph_service.export_graph_data()

@router.post("/match-job", response_model=Dict[str, Any])
def match_job(req: MatchJobRequest, actor: Principal = Depends(authorize)):
    require_owner(actor, req.student_id)
    student = db_service.get_student_by_id(req.student_id)
    if not student:
        raise HTTPException(status_code=404, detail="Student not found")

    student_skills = [s.lower() for s in student.get("skills", [])]
    req_skills = [s.lower() for s in req.required_skills]
    
    matched = [s for s in req_skills if s in student_skills]
    missing = [s for s in req_skills if s not in student_skills]
    
    skill_compat = (len(matched) / max(1, len(req_skills))) * 100.0
    overall_match = skill_compat

    return {
        "student_id": req.student_id,
        "overall_match_score": round(overall_match, 1),
        "skill_compatibility": round(skill_compat, 1),
        "matched_skills": matched,
        "missing_skills": missing,
        "explanation": f"Matched {len(matched)} of {len(req_skills)} required skills for this job description."
    }
