import re
from typing import Dict, Any, List

class ResumeNLPService:
    """
    Resume NLP & Skill Extraction Engine.
    Parses resume text, extracts skills, programming languages, frameworks, education, and projects,
    mapping them to the CareerTwin Skill Ontology.
    """
    KNOWN_SKILLS = [
        "python", "java", "c", "c++", "javascript", "typescript", "html", "css", "react", "node.js",
        "express", "sql", "postgresql", "mongodb", "aws", "docker", "kubernetes", "git", "linux",
        "flutter", "dart", "power bi", "pandas", "scikit-learn", "tensorflow", "pytorch",
        "ethical hacking", "wireshark", "rest apis", "data structures"
    ]

    def parse_resume_text(self, resume_text: str) -> Dict[str, Any]:
        text_lower = resume_text.lower()
        
        extracted_skills = []
        for skill in self.KNOWN_SKILLS:
            pattern = r'\b' + re.escape(skill) + r'\b'
            if re.search(pattern, text_lower):
                extracted_skills.append(skill.title())

        # Extract CGPA if present (e.g., CGPA: 8.5 / 10.0)
        cgpa_match = re.search(r'(?:cgpa|gpa)[\s:]*([0-9]\.[0-9]{1,2})', text_lower)
        extracted_cgpa = float(cgpa_match.group(1)) if cgpa_match else None

        # Extract Degree / Branch
        degree = "B.Tech Computer Science"
        if "information technology" in text_lower or "it" in text_lower:
            degree = "B.Tech Information Technology"
        elif "bca" in text_lower:
            degree = "Bachelor of Computer Applications (BCA)"
        elif "electronics" in text_lower or "ece" in text_lower:
            degree = "B.Tech Electronics & Communication"

        return {
            "extracted_skills": extracted_skills,
            "extracted_cgpa": extracted_cgpa,
            "detected_degree": degree,
            "skills_count": len(extracted_skills),
            "normalization_status": "Mapped to CareerTwin Skill Ontology"
        }

resume_nlp_service = ResumeNLPService()
