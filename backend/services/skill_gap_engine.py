import numpy as np
from typing import Dict, Any, List
from services.embedding_provider import embedding_provider
from services.knowledge_graph_service import knowledge_graph_service

class SkillGapEngine:
    """
    Semantic Skill-Gap Engine.
    Combines Vector Similarity + Skill Proficiency Delta + Knowledge Graph Prerequisite Dependency.
    """
    def __init__(self):
        pass

    def compute_semantic_skill_gap(self, student_skills: List[str], required_skills: List[str]) -> Dict[str, Any]:
        student_set = set(s.lower() for s in student_skills)
        acquired = []
        missing = []

        for req in required_skills:
            if req.lower() in student_set:
                acquired.append(req)
            else:
                missing.append(req)

        # Semantic Similarity Score between student skill vector & target requirement vector
        student_text = " ".join(student_skills) if student_skills else "beginner CS student"
        target_text = " ".join(required_skills) if required_skills else "general IT role"

        emb_student = np.array(embedding_provider.get_embedding(student_text))
        emb_target = np.array(embedding_provider.get_embedding(target_text))

        n_s = np.linalg.norm(emb_student)
        n_t = np.linalg.norm(emb_target)
        semantic_sim = float(np.dot(emb_student, emb_target) / (n_s * n_t)) if (n_s > 0 and n_t > 0) else 0.5

        # Graph-aware prerequisite sequence for missing skills
        sequenced_gaps = knowledge_graph_service.validate_learning_sequence(student_skills, missing)

        readiness_pct = (len(acquired) / max(1, len(required_skills))) * 100.0

        return {
            "acquired_skills": acquired,
            "missing_skills": missing,
            "semantic_similarity": round(semantic_sim * 100, 1),
            "readiness_percentage": round(readiness_pct, 1),
            "graph_sequenced_gaps": sequenced_gaps
        }

skill_gap_engine = SkillGapEngine()
