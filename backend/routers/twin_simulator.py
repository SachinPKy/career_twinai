from fastapi import APIRouter, Body
from typing import Dict, Any, Optional
from pydantic import BaseModel, Field
from services.twin_simulator_service import twin_simulator_service

router = APIRouter(prefix="/api/simulator", tags=["Digital Twin Simulator"])

class SimulationRequest(BaseModel):
    student_vector: Dict[str, float] = Field(
        default={
            "dsa": 65,
            "system_design": 50,
            "cloud_devops": 60,
            "ai_data": 75,
            "web_mobile": 70,
            "soft_skills": 80
        },
        description="6-Dimensional Skill Vector"
    )
    target_role: str = "Data Analyst"
    cgpa: float = 7.8
    cert_count: int = 2
    project_count: int = 3

@router.post("/run")
def run_twin_simulation(payload: SimulationRequest):
    """
    Run mathematical vector space simulation for Digital Twin.
    Computes Cosine Similarity, Sigmoid Placement Probability, CTC Forecast, and Marginal Bottleneck ROI.
    """
    result = twin_simulator_service.simulate_twin(
        student_vector=payload.student_vector,
        target_role=payload.target_role,
        cgpa=payload.cgpa,
        cert_count=payload.cert_count,
        project_count=payload.project_count
    )
    return result

@router.get("/roles")
def get_available_benchmark_roles():
    """Return list of supported benchmark roles and their 6D target vectors."""
    return {
        "roles": list(twin_simulator_service.ROLE_BENCHMARKS.keys()),
        "benchmarks": twin_simulator_service.ROLE_BENCHMARKS
    }
