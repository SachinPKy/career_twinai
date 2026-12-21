from fastapi import APIRouter, UploadFile, File, Form, HTTPException
from typing import Dict, Any, Optional
from services.certificate_analyzer_service import certificate_analyzer_service

router = APIRouter(prefix="/api/certificates", tags=["Certificate Verification"])

@router.post("/verify", response_model=Dict[str, Any])
async def verify_certificate(
    file: UploadFile = File(...),
    student_id: Optional[str] = Form(None),
    student_name: Optional[str] = Form(None)
):
    """Screen an uploaded document for review. Only the issuer can confirm authenticity."""
    try:
        contents = await file.read(25 * 1024 * 1024 + 1)
        if len(contents) > 25 * 1024 * 1024:
            raise HTTPException(413, "Certificate exceeds 25 MB.")
        if not contents:
            raise HTTPException(status_code=400, detail="Uploaded file is empty.")

        analysis_report = certificate_analyzer_service.analyze_nptel_certificate(
            file_bytes=contents,
            filename=file.filename or "certificate.pdf",
            expected_student_name=student_name or "",
            content_type=file.content_type or "image/jpeg"
        )

        return analysis_report
    except HTTPException:
        raise
    except Exception as error:
        raise HTTPException(422, "Could not screen this document.") from error
