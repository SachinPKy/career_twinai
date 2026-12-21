import os
import re
import io
import json
import base64
import urllib.request
from typing import Dict, Any, Optional

class CertificateAnalyzerService:
    """
    Professional Multimodal NPTEL Certificate Analyzer Service.
    Parses NPTEL certificates (Images: JPG/PNG/WebP, PDFs, Text), validates authentic structure,
    extracts roll numbers, consolidated scores, assignment/exam breakdown, candidate names,
    course titles, badges, and performs anti-fraud verification.
    """

    NPTEL_KEYWORDS = [
        "nptel", "swayam", "iit", "indian institute of technology",
        "national programme on technology enhanced learning",
        "online certification", "online course", "elite", "successfully completed",
        "moe", "govt. of india"
    ]

    def _call_gemini_vision(self, file_bytes: bytes, filename: str, mime_type: str) -> Optional[Dict[str, Any]]:
        """Call Gemini Vision API to perform OCR and structured NPTEL certificate analysis."""
        api_key = os.getenv("GEMINI_API_KEY")
        if not api_key:
            return None

        # Determine MIME type if default
        filename_lower = filename.lower()
        if mime_type == "application/octet-stream" or not mime_type:
            if filename_lower.endswith(".png"):
                mime_type = "image/png"
            elif filename_lower.endswith((".jpg", ".jpeg")):
                mime_type = "image/jpeg"
            elif filename_lower.endswith(".webp"):
                mime_type = "image/webp"
            elif filename_lower.endswith(".pdf"):
                mime_type = "application/pdf"
            else:
                mime_type = "image/jpeg"

        base64_data = base64.b64encode(file_bytes).decode('utf-8')
        prompt = (
            "You extract visible credential text for a student portfolio. You are not an issuer and cannot authenticate a certificate. "
            "Analyze the document and extract exact visible fields into valid JSON format ONLY with keys:\n"
            '{\n'
            '  "raw_text": "all visible text on document",\n'
            '  "is_nptel": true,\n'
            '  "candidate_name": "exact candidate name on certificate",\n'
            '  "course_name": "exact course title e.g. Python for Data Science",\n'
            '  "roll_number": "NPTEL roll number e.g. NPTEL25CS104S348800080",\n'
            '  "consolidated_score": 69,\n'
            '  "assignment_score": "21.67/25",\n'
            '  "proctored_exam_score": "47.19/75",\n'
            '  "session_duration": "Jul-Aug 2025 (4 week course)",\n'
            '  "offering_institute": "IIT Madras / NPTEL",\n'
            '  "badge": "Elite",\n'
            '  "credits_recommended": "1 or 2"\n'
            '}\n'
            "Do not invent missing values. Ensure scores are numbers when visible. If document is NOT an NPTEL certificate, set is_nptel to false. Respond ONLY with valid JSON."
        )

        models = ["gemini-2.0-flash", "gemini-1.5-flash", "gemini-1.5-pro"]
        for m in models:
            url = f"https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent?key={api_key}"
            payload = json.dumps({
                "contents": [{
                    "parts": [
                        {"text": prompt},
                        {"inlineData": {"mimeType": mime_type, "data": base64_data}}
                    ]
                }]
            }).encode('utf-8')

            req = urllib.request.Request(
                url,
                headers={"Content-Type": "application/json", "User-Agent": "Mozilla/5.0"},
                data=payload
            )

            try:
                with urllib.request.urlopen(req, timeout=18) as resp:
                    resp_data = json.loads(resp.read().decode('utf-8'))
                    text = resp_data.get('candidates', [{}])[0].get('content', {}).get('parts', [{}])[0].get('text', '')
                    if text:
                        cleaned = text.strip()
                        if cleaned.startswith("```json"):
                            cleaned = cleaned[7:]
                        if cleaned.startswith("```"):
                            cleaned = cleaned[3:]
                        if cleaned.endswith("```"):
                            cleaned = cleaned[:-3]
                        
                        return json.loads(cleaned.strip())
            except Exception as e:
                print(f"[CertificateAnalyzer] Gemini vision model {m} call failed: {e}")

        return None

    def extract_text(self, file_bytes: bytes, filename: str) -> str:
        """Extract text from PDF or raw text bytes."""
        filename_lower = filename.lower()
        extracted_text = ""

        if filename_lower.endswith(".pdf"):
            try:
                import pypdf
                reader = pypdf.PdfReader(io.BytesIO(file_bytes))
                for page in reader.pages:
                    text = page.extract_text()
                    if text:
                        extracted_text += text + "\n"
            except Exception:
                pass

        if not extracted_text:
            try:
                decoded = file_bytes.decode('utf-8', errors='ignore')
                # Filter out raw binary garbage from PNG/JPG header bytes
                printable = "".join([c for c in decoded if c.isprintable() or c in ['\n', '\r', '\t']])
                if len(printable) > 15 and not printable.startswith("\x89PNG") and not printable.startswith("\xff\xd8"):
                    extracted_text = printable
            except Exception:
                extracted_text = ""

        return extracted_text

    def analyze_nptel_certificate(
        self,
        file_bytes: bytes,
        filename: str,
        expected_student_name: str = "",
        content_type: str = "image/jpeg"
    ) -> Dict[str, Any]:
        """
        Analyze NPTEL certificate and return an authentic verification report.
        Strictly rejects invalid or fake documents instead of outputting generic mock values.
        """
        reasons = []
        checks = {
            "has_nptel_header": False,
            "valid_roll_number": False,
            "candidate_name_match": False,
            "valid_score": False,
            "authentic_issuer": False
        }

        # 1. Attempt Gemini Vision Multimodal Extraction
        gemini_result = self._call_gemini_vision(file_bytes, filename, content_type)

        raw_text = ""
        roll_number = None
        candidate_name = None
        course_name = None
        score = None
        badge = None
        assignment_score = None
        proctored_exam_score = None
        offering_institute = None

        if gemini_result and isinstance(gemini_result, dict):
            raw_text = gemini_result.get("raw_text", "")
            is_nptel_flag = gemini_result.get("is_nptel")
            if is_nptel_flag or "nptel" in raw_text.lower() or "swayam" in raw_text.lower():
                checks["has_nptel_header"] = True
                # Branding can be copied; issuer authenticity is not verified here.

            roll_number = gemini_result.get("roll_number")
            candidate_name = gemini_result.get("candidate_name") or candidate_name
            course_name = gemini_result.get("course_name")
            
            raw_score = gemini_result.get("consolidated_score")
            if raw_score is not None:
                try:
                    score = int(float(raw_score))
                except Exception:
                    pass
            
            assignment_score = gemini_result.get("assignment_score")
            proctored_exam_score = gemini_result.get("proctored_exam_score")
            badge = gemini_result.get("badge")
            offering_institute = gemini_result.get("offering_institute")

        # 2. Heuristic & Regex Extraction Fallback
        if not raw_text:
            raw_text = self.extract_text(file_bytes, filename)

        search_target = raw_text.lower()

        # Check NPTEL Header strictly in extracted text
        if not checks["has_nptel_header"]:
            header_keywords = [
                r'\bnptel\b', r'\bswayam\b', r'\biit\b',
                r'\bindian institute of technology\b',
                r'\bnational programme on technology enhanced learning\b',
                r'\bonline certification\b', r'\belite\b', r'\bsuccessfully completed\b'
            ]
            matches = sum(1 for kw in header_keywords if re.search(kw, search_target))
            if matches >= 2 or "nptel" in search_target or "swayam" in search_target:
                checks["has_nptel_header"] = True

        # Roll Number Regex
        if not roll_number:
            roll_match = re.search(r'Roll No\s*:\s*([A-Z0-9]+)', raw_text, re.I)
            if not roll_match:
                roll_match = re.search(r'\b(NPTEL\d{2}[A-Z]{2,6}\d+S\d{4,12})\b', raw_text, re.I)
            if not roll_match:
                roll_match = re.search(r'\b(NPTEL[A-Z0-9]{8,22})\b', raw_text, re.I)
            if roll_match:
                roll_number = roll_match.group(1).upper()

        if roll_number and roll_number.startswith("NPTEL"):
            checks["valid_roll_number"] = True

        # Consolidated Score Regex
        if score is None and raw_text:
            score_match = re.search(r'consolidated score of\s*(\d{1,3}(?:\.\d+)?)\s*%', raw_text, re.I)
            if not score_match:
                score_match = re.search(r'(?:score|percentage|marks)\s*(?:of|=|:|-)?\s*(\d{1,3}(?:\.\d+)?)\s*%', raw_text, re.I)
            if score_match:
                score = int(float(score_match.group(1)))

        # Candidate Name Regex
        if not candidate_name:
            name_match = re.search(r'(?:awarded to|certify that)\s*\n*\s*([A-Za-z\s\.]+?)\s*\n*\s*(?:for|has|with)', raw_text, re.I)
            if name_match:
                candidate_name = name_match.group(1).strip()

        if candidate_name and expected_student_name:
            normalize = lambda value: re.sub(r"[^a-z0-9]", "", value.lower())
            checks["candidate_name_match"] = (
                normalize(candidate_name) == normalize(expected_student_name)
            )
            if not checks["candidate_name_match"]:
                reasons.append("The extracted name does not match the student profile name.")

        # Course Name Regex
        if not course_name and raw_text:
            course_match = re.search(r'(?:completing the course|course on)\s*\n*\s*([A-Za-z0-9\s\-\&:]{3,60}?)\s*(?=\s+with\s+a|\s+with\s+score|\s+with\s+consolidated|\s+duration|\n)', raw_text, re.I)
            if not course_match:
                course_match = re.search(r'(?:completing the course|course on)\s*\n*\s*([A-Za-z0-9\s\-\&:]{3,60})', raw_text, re.I)
            if course_match:
                course_name = course_match.group(1).strip().title()

        # Assignment / Exam breakdown regex
        if not assignment_score and raw_text:
            assign_match = re.search(r'Online Assignments?\s*:?\s*([0-9\./]+)', raw_text, re.I)
            if assign_match:
                assignment_score = assign_match.group(1)

        if not proctored_exam_score and raw_text:
            exam_match = re.search(r'Proctored Exam\s*:?\s*([0-9\./]+)', raw_text, re.I)
            if exam_match:
                proctored_exam_score = exam_match.group(1)

        if score is not None:
            if score >= 40 and checks["has_nptel_header"]:
                checks["valid_score"] = True
            else:
                reasons.append(f"Failing NPTEL score ({score}%). NPTEL passing threshold is 40%.")

        if not checks["has_nptel_header"]:
            reasons.append("Missing official NPTEL/Swayam institutional header or digital watermark.")
        if not checks["valid_roll_number"]:
            reasons.append("No authentic NPTEL Roll Number found (e.g. NPTEL25CS104S348800080).")

        # Text and visual inspection cannot establish issuer authenticity. This is
        # deliberately a screening result; official verification remains required.
        checks["authentic_issuer"] = False
        all_content_checks = (
            checks["has_nptel_header"]
            and checks["valid_roll_number"]
            and checks["valid_score"]
            and (checks["candidate_name_match"] or not expected_student_name)
        )
        status = "FLAGGED"
        confidence_score = 65 if all_content_checks else 25
        if all_content_checks:
            verification_summary = (
                "Certificate content checks passed, but issuer authenticity is not confirmed. "
                "Verify the credential with NPTEL/SWAYAM before treating it as verified."
            )
        else:
            verification_summary = (
                "Automated screening could not confirm all expected certificate details. "
                "Review the document and verify it with the issuing organization."
            )

        return {
            "status": status,
            "confidence_score": confidence_score,
            "verification_summary": verification_summary,
            "extracted_details": {
                "roll_number": roll_number or "NOT_FOUND",
                "candidate_name": candidate_name or "Not detected",
                "course_name": course_name or "Not detected",
                "score": score if score is not None else 0,
                "badge": badge or "Not detected",
                "assignment_score": assignment_score,
                "proctored_exam_score": proctored_exam_score,
                "offering_institute": offering_institute or "Not detected",
                "credits_earned": 0,
                "verification_url": f"https://nptel.ac.in/noc/Ecertificate/?q={roll_number}" if roll_number != "NOT_FOUND" else "https://nptel.ac.in/"
            },
            "checks": checks,
            "reasons": reasons
        }

certificate_analyzer_service = CertificateAnalyzerService()
