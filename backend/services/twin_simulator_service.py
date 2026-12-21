import numpy as np
from typing import Dict, Any, List

class TwinSimulatorService:
    """
    Mathematical Digital Twin Simulation & Vector Space Analysis Engine.
    Implements cosine similarity matching, weighted readiness vector space,
    sigmoid placement probability forecasting, and marginal ROI bottleneck analysis.
    """

    ROLE_BENCHMARKS = {
        "Data Analyst": {
            "dsa": 55,
            "system_design": 40,
            "cloud_devops": 45,
            "ai_data": 90,
            "web_mobile": 35,
            "soft_skills": 75,
            "base_salary": 8.5
        },
        "Cloud & DevOps Engineer": {
            "dsa": 60,
            "system_design": 85,
            "cloud_devops": 95,
            "ai_data": 40,
            "web_mobile": 50,
            "soft_skills": 70,
            "base_salary": 12.0
        },
        "Full Stack Developer": {
            "dsa": 80,
            "system_design": 75,
            "cloud_devops": 65,
            "ai_data": 45,
            "web_mobile": 95,
            "soft_skills": 70,
            "base_salary": 11.0
        },
        "Machine Learning Engineer": {
            "dsa": 85,
            "system_design": 70,
            "cloud_devops": 60,
            "ai_data": 95,
            "web_mobile": 40,
            "soft_skills": 65,
            "base_salary": 14.5
        },
        "Cybersecurity Specialist": {
            "dsa": 65,
            "system_design": 85,
            "cloud_devops": 80,
            "ai_data": 50,
            "web_mobile": 45,
            "soft_skills": 75,
            "base_salary": 10.5
        },
        "Mobile App Developer": {
            "dsa": 75,
            "system_design": 65,
            "cloud_devops": 50,
            "ai_data": 40,
            "web_mobile": 95,
            "soft_skills": 75,
            "base_salary": 9.5
        }
    }

    SKILL_KEYS = ["dsa", "system_design", "cloud_devops", "ai_data", "web_mobile", "soft_skills"]
    SKILL_NAMES = {
        "dsa": "Data Structures & Algorithms",
        "system_design": "System Design & Architecture",
        "cloud_devops": "Cloud & DevOps",
        "ai_data": "AI, ML & Data Science",
        "web_mobile": "Web & Mobile Engineering",
        "soft_skills": "Leadership & Soft Skills"
    }

    def simulate_twin(
        self,
        student_vector: Dict[str, float],
        target_role: str = "Data Analyst",
        cgpa: float = 7.8,
        cert_count: int = 2,
        project_count: int = 3
    ) -> Dict[str, Any]:
        role_bench = self.ROLE_BENCHMARKS.get(target_role, self.ROLE_BENCHMARKS["Data Analyst"])
        
        # Build vectors
        v_student = np.array([float(student_vector.get(k, 50)) for k in self.SKILL_KEYS])
        v_role = np.array([float(role_bench[k]) for k in self.SKILL_KEYS])
        
        # 1. Cosine Similarity Calculation
        norm_student = np.linalg.norm(v_student)
        norm_role = np.linalg.norm(v_role)
        if norm_student == 0 or norm_role == 0:
            cosine_sim = 0.0
        else:
            cosine_sim = float(np.dot(v_student, v_role) / (norm_student * norm_role))
        
        # 2. Weighted Readiness Fitness (%)
        fitness_ratio = np.minimum(1.0, v_student / np.maximum(1.0, v_role))
        weights = np.array([0.20, 0.18, 0.18, 0.20, 0.14, 0.10])
        readiness_score = float(np.sum(fitness_ratio * weights) * 100)
        
        # 3. Sigmoid Placement Probability Model
        # Factors: Readiness Score, CGPA, Certifications, Projects
        cgpa_bonus = (cgpa - 6.0) * 4.0  # e.g., CGPA 8.0 gives +8 pts
        cert_bonus = min(12.0, cert_count * 3.0)
        project_bonus = min(12.0, project_count * 2.5)
        
        effective_readiness = readiness_score * 0.70 + cgpa_bonus + cert_bonus + project_bonus
        
        # Sigmoid function for placement probability
        # P(Offer) = 1 / (1 + exp(-0.08 * (effective_readiness - 60)))
        sigmoid_val = 1.0 / (1.0 + np.exp(-0.08 * (effective_readiness - 60)))
        placement_probability = round(float(sigmoid_val * 100), 1)
        
        # 4. Projected Starting CTC (LPA)
        base_salary = role_bench["base_salary"]
        projected_ctc = round(base_salary * (0.60 + 0.65 * (readiness_score / 100.0)), 2)
        
        # 5. Marginal ROI & Bottleneck Skill Analysis
        bottlenecks = []
        for idx, k in enumerate(self.SKILL_KEYS):
            gap = role_bench[k] - v_student[idx]
            if gap > 0:
                # Compute hypothetical gain if this skill is boosted by 20 points
                v_student_boost = v_student.copy()
                v_student_boost[idx] = min(100.0, v_student_boost[idx] + 20.0)
                fit_boost = np.minimum(1.0, v_student_boost / np.maximum(1.0, v_role))
                score_boost = float(np.sum(fit_boost * weights) * 100)
                eff_boost = score_boost * 0.70 + cgpa_bonus + cert_bonus + project_bonus
                sig_boost = 1.0 / (1.0 + np.exp(-0.08 * (eff_boost - 60)))
                prob_boost = round(float(sig_boost * 100) - placement_probability, 1)
                
                bottlenecks.append({
                    "skill_key": k,
                    "skill_name": self.SKILL_NAMES[k],
                    "current_level": float(v_student[idx]),
                    "target_benchmark": float(role_bench[k]),
                    "gap": round(float(gap), 1),
                    "marginal_roi_boost": max(0.5, prob_boost)
                })
        
        bottlenecks.sort(key=lambda x: x["marginal_roi_boost"], reverse=True)
        
        # 6. 6-Month Projected Evolution Points (Month 0 to Month 6)
        evolution_trajectory = []
        for m in range(0, 7):
            m_factor = (m / 6.0)
            m_readiness = min(98.0, readiness_score + (95.0 - readiness_score) * m_factor * 0.8)
            m_prob = min(99.0, placement_probability + (98.0 - placement_probability) * m_factor * 0.85)
            evolution_trajectory.append({
                "month": m,
                "label": f"Month {m}" if m > 0 else "Today",
                "readiness": round(m_readiness, 1),
                "placement_probability": round(m_prob, 1),
                "projected_ctc": round(base_salary * (0.60 + 0.65 * (m_readiness / 100.0)), 2)
            })

        return {
            "target_role": target_role,
            "cosine_similarity": round(cosine_sim, 3),
            "match_percentage": round(cosine_sim * 100, 1),
            "readiness_score": round(readiness_score, 1),
            "placement_probability": placement_probability,
            "projected_ctc_lpa": projected_ctc,
            "student_vector": {k: float(v_student[idx]) for idx, k in enumerate(self.SKILL_KEYS)},
            "benchmark_vector": {k: float(role_bench[k]) for k in self.SKILL_KEYS},
            "top_bottlenecks": bottlenecks[:3],
            "evolution_trajectory": evolution_trajectory
        }

twin_simulator_service = TwinSimulatorService()
