from fastapi import Depends
from services.access import authorize, require_owner, Principal, placement_only
from fastapi import APIRouter, HTTPException
from typing import Dict, Any, List, Optional
from pydantic import BaseModel
from services.ml_engine import ml_engine
from services.rag_evaluator import rag_evaluator
from services.resume_nlp_service import resume_nlp_service
from services.firebase_service import db_service

router = APIRouter(prefix="/api/ml", tags=["ML Research & Evaluation"])

class CareerPredictXAIRequest(BaseModel):
    student_id: str

class ResumeParseRequest(BaseModel):
    resume_text: str

@router.get("/evaluation", response_model=Dict[str, Any], dependencies=[Depends(placement_only)])
def get_ml_evaluation():
    if not ml_engine.is_trained:
        ml_engine.train_and_evaluate_all()
    return {
        "model_evaluations": ml_engine.evaluation_results,
        "training_metadata": ml_engine.training_metadata,
    }

@router.get("/rag-evaluation", response_model=Dict[str, Any], dependencies=[Depends(placement_only)])
def get_rag_evaluation():
    return rag_evaluator.evaluate_system_ab_testing()

@router.post("/career-predict-explain", response_model=Dict[str, Any])
def predict_career_explain(req: CareerPredictXAIRequest, actor: Principal = Depends(authorize)):
    require_owner(actor, req.student_id)
    student = db_service.get_student_by_id(req.student_id)
    if not student:
        raise HTTPException(status_code=404, detail="Student not found")

    res = ml_engine.predict_career_with_xai(student)
    return {
        "student_id": req.student_id,
        "prediction_xai": res
    }

@router.post("/resume/parse", response_model=Dict[str, Any])
def parse_resume(req: ResumeParseRequest):
    return resume_nlp_service.parse_resume_text(req.resume_text)
