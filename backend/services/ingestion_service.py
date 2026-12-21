import re
import json
from typing import List, Dict, Any
from services.vector_store import vector_store

class IngestionService:
    """
    Structure-Aware Document Ingestion & Chunking Pipeline.
    Accepts plain text or structured JSON career records.
    Preserves document structure, metadata, and skill attributes.
    """
    def __init__(self):
        pass

    def chunk_text_structure_aware(
        self,
        text: str,
        doc_id: str,
        title: str = "Document",
        source: str = "Knowledge Base",
        default_metadata: Dict[str, Any] = None
    ) -> List[Dict[str, Any]]:
        default_metadata = default_metadata or {}
        
        # Split text into logical sections based on headers (# or UPPERCASE or double newlines)
        raw_sections = re.split(r'\n(?=#|\b[A-Z\s]{4,}:|\n)', text)
        chunks = []
        
        for idx, section in enumerate(raw_sections):
            clean_sec = section.strip()
            if not clean_sec:
                continue

            # Detect Section Header if present
            first_line = clean_sec.split('\n')[0]
            header = first_line.replace('#', '').strip() if first_line.startswith('#') else f"Section {idx + 1}"

            chunk_id = f"{doc_id}_chunk_{idx + 1}"
            metadata = {
                "document_id": doc_id,
                "title": title,
                "section": header,
                "source": source,
                "page": (idx // 3) + 1,
                **default_metadata
            }

            chunks.append({
                "chunk_id": chunk_id,
                "document_id": doc_id,
                "text": clean_sec,
                "metadata": metadata
            })

        return chunks

    def ingest_json_knowledge(self, json_data: List[Dict[str, Any]], category_label: str = "Career Knowledge") -> int:
        chunks_to_add = []
        for idx, item in enumerate(json_data):
            doc_id = item.get("id", f"json_{idx}")
            title = item.get("title") or item.get("name") or f"Item {idx}"
            
            # Format informative text representation
            text = f"Title: {title}\n"
            if "description" in item:
                text += f"Description: {item['description']}\n"
            if "required_skills" in item:
                text += f"Required Skills: {', '.join(item['required_skills'])}\n"
            if "category" in item:
                text += f"Category: {item['category']}\n"
            if item.get("optional_skills"):
                text += f"Optional skills: {', '.join(item['optional_skills'])}\n"

            metadata = {
                "document_id": doc_id,
                "title": title,
                "career": item.get("title") or item.get("job_role"),
                "category": item.get("category"),
                "difficulty": item.get("difficulty", "Intermediate"),
                "content_type": category_label,
                "source": "careers.json", "section": "Role profile"
            }

            chunks_to_add.append({
                "chunk_id": f"{doc_id}_c1",
                "document_id": doc_id,
                "text": text.strip(),
                "metadata": metadata
            })

        vector_store.add_chunks_batch(chunks_to_add)
        return len(chunks_to_add)

ingestion_service = IngestionService()
