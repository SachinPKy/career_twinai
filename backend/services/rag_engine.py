import os
import time
import json
import urllib.request
from typing import Dict, Any, List, Optional
from services.vector_store import vector_store
from services.embedding_provider import embedding_provider
from services.knowledge_graph_service import knowledge_graph_service

class RAGEngine:
    """
    Personalized CareerTwin Production RAG Engine.
    Executes Query Rewriting, Hybrid Retrieval (Semantic Vector + Lexical Keyword), Metadata Filtering,
    Knowledge Graph Prerequisite Validation, Context Compression, Grounded LLM Advice Generation, and Source Citations.
    """
    def __init__(self):
        pass

    def _call_gemini_llm(self, prompt: str, timeout: float) -> Optional[str]:
        api_key = os.getenv("GEMINI_API_KEY")
        if not api_key:
            return None
        models = [os.getenv("GEMINI_MODEL","gemini-2.5-flash")]
        for m in models:
            url = f"https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent?key={api_key}"
            payload = json.dumps({
                "contents": [{"parts": [{"text": prompt}]}]
            }).encode('utf-8')
            req = urllib.request.Request(
                url,
                headers={"Content-Type": "application/json", "User-Agent": "Mozilla/5.0"},
                data=payload
            )
            try:
                with urllib.request.urlopen(req, timeout=timeout) as resp:
                    data = json.loads(resp.read().decode('utf-8'))
                    text = data.get('candidates', [{}])[0].get('content', {}).get('parts', [{}])[0].get('text')
                    if text and text.strip():
                        return text.strip()
            except Exception as e:
                print(f"[RAGEngine] Gemini model {m} call failed: {type(e).__name__}")
        return None

    def _call_groq_llm(self, prompt: str, timeout: float) -> Optional[str]:
        api_key = os.getenv("GROQ_API_KEY")
        if not api_key:
            return None
        models = [os.getenv("GROQ_MODEL","openai/gpt-oss-20b")]
        for m in models:
            url = "https://api.groq.com/openai/v1/chat/completions"
            payload = json.dumps({
                "model": m,
                "messages": [
                    {"role": "system", "content": "You are CareerTwin AI Advisor, an expert academic and placement guide for engineering students, faculty, and recruiters."},
                    {"role": "user", "content": prompt}
                ],
                "temperature": 0.7
            }).encode('utf-8')
            req = urllib.request.Request(
                url,
                headers={
                    "Authorization": f"Bearer {api_key}",
                    "Content-Type": "application/json",
                    "User-Agent": "Mozilla/5.0"
                },
                data=payload
            )
            try:
                with urllib.request.urlopen(req, timeout=timeout) as resp:
                    data = json.loads(resp.read().decode('utf-8'))
                    text = data.get('choices', [{}])[0].get('message', {}).get('content')
                    if text and text.strip():
                        return text.strip()
            except Exception as e:
                print(f"[RAGEngine] Groq model {m} call failed: {type(e).__name__}")
        return None

    def _call_xai_llm(self, prompt: str, timeout: float) -> Optional[str]:
        """Call xAI Grok through its OpenAI-compatible chat endpoint."""
        api_key = os.getenv("GROK_API_KEY") or os.getenv("XAI_API_KEY")
        if not api_key:
            return None
        payload = json.dumps({
            "model": os.getenv("GROK_MODEL", "grok-4.7"),
            "messages": [
                {"role": "system", "content": "You are CareerTwin AI Advisor, a careful academic and career mentor. Follow the requested Markdown structure and ground factual claims in supplied context."},
                {"role": "user", "content": prompt},
            ],
            "temperature": 0.5,
        }).encode("utf-8")
        req = urllib.request.Request(
            "https://api.x.ai/v1/chat/completions",
            headers={"Authorization": f"Bearer {api_key}", "Content-Type": "application/json"},
            data=payload,
        )
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                data = json.loads(resp.read().decode("utf-8"))
            text = data.get("choices", [{}])[0].get("message", {}).get("content")
            return text.strip() if text and text.strip() else None
        except Exception as e:
            print(f"[RAGEngine] xAI Grok call failed: {type(e).__name__}")
            return None

    def _call_nvidia_llm(self, prompt: str, timeout: float) -> Optional[str]:
        api_key = os.getenv("NVIDIA_API_KEY", "")
        if not api_key:
            return None
        models = [os.getenv("NVIDIA_MODEL","deepseek-ai/deepseek-v4.1-flash")]
        url = "https://integrate.api.nvidia.com/v1/chat/completions"
        for m in models:
            payload = json.dumps({
                "model": m,
                "messages": [
                    {"role": "system", "content": "You are CareerTwin AI Advisor, an expert academic and placement guide for engineering students, faculty, and recruiters."},
                    {"role": "user", "content": prompt}
                ],
                "temperature": 0.7,
                "max_tokens": 1024
            }).encode('utf-8')
            req = urllib.request.Request(
                url,
                headers={
                    "Authorization": f"Bearer {api_key}",
                    "Content-Type": "application/json",
                    "User-Agent": "Mozilla/5.0"
                },
                data=payload
            )
            try:
                with urllib.request.urlopen(req, timeout=timeout) as resp:
                    data = json.loads(resp.read().decode('utf-8'))
                    msg = data.get('choices', [{}])[0].get('message', {})
                    text = msg.get('content')
                    if text and text.strip():
                        return text.strip()
            except Exception as e:
                print(f"[RAGEngine] NVIDIA model {m} call failed: {type(e).__name__}")
        return None

    def generate_llm_response(self, prompt: str) -> Optional[str]:
        # Leave time for the app to render a local source if providers fail.
        deadline = time.monotonic() + 18
        for call in (self._call_gemini_llm, self._call_xai_llm,
                     self._call_nvidia_llm, self._call_groq_llm):
            remaining = deadline - time.monotonic()
            if remaining < 1:
                break
            answer = call(prompt, timeout=min(8,remaining))
            if answer:
                return answer
        return None

    def rewrite_query_with_digital_twin(self, user_query: str, student_twin: Optional[Dict[str, Any]]) -> str:
        """Query transformation using Student Digital Twin context."""
        if not student_twin:
            return user_query

        target_role = student_twin.get("target_role") or ""
        skills = ", ".join(student_twin.get("skills", {}).keys() if isinstance(student_twin.get("skills"), dict) else student_twin.get("skills", []))
        skill_gaps = ", ".join(student_twin.get("skill_gap", []))

        rewritten = f"For a student targeting {target_role} with current skills [{skills}] and skill gaps [{skill_gaps}]: {user_query}"
        return rewritten

    def hybrid_retrieval(self, query: str, top_k: int = 6, metadata_filter=None):
        return vector_store.hybrid_search(query, top_k, metadata_filter)

    def generate_personalized_rag_response(
        self,
        user_query: str,
        student_twin: Optional[Dict[str, Any]] = None,
        use_advanced_rag: bool = True,
        use_langgraph: bool = True
    ) -> Dict[str, Any]:
        if use_langgraph:
            from services.langgraph_rag_engine import langgraph_rag_engine
            res = langgraph_rag_engine.run(user_query, student_twin)
            res["advanced_rag_enabled"] = use_advanced_rag
            return res

        # Step 1: Query Rewriting
        rewritten_query = self.rewrite_query_with_digital_twin(user_query, student_twin) if use_advanced_rag else user_query

        # Step 2: Hybrid Retrieval & Metadata Filtering
        retrieved_chunks = knowledge_graph_service.question_context(user_query)
        if not retrieved_chunks:
            retrieved_chunks = [doc for doc in self.hybrid_retrieval(rewritten_query, top_k=4)
                                if doc.get("hybrid_score", 0) >= 0.2]

        # Step 3: Knowledge Graph Prerequisite Check
        kg_context = ""
        if student_twin and student_twin.get("skill_gap"):
            gaps = student_twin.get("skill_gap", [])
            curr_skills = list(student_twin.get("skills", {}).keys()) if isinstance(student_twin.get("skills"), dict) else student_twin.get("skills", [])
            kg_sequenced = knowledge_graph_service.validate_learning_sequence(curr_skills, gaps)
            if kg_sequenced:
                top_item = kg_sequenced[0]
                kg_context = f"\n[Knowledge Graph Prerequisite Note]: {top_item['priority_reason']}"

        # Step 4: Context Compression & Citations Construction
        context_snippets = []
        citations = []
        for idx, chunk in enumerate(retrieved_chunks):
            meta = chunk.get("metadata", {})
            src_name = meta.get("title") or meta.get("source") or f"Doc {idx+1}"
            sec_name = meta.get("section", "General")
            page_num = meta.get("page")

            context_snippets.append(f"--- Document Source: {src_name} ({sec_name}) ---\n{chunk['text']}")
            citations.append({
                "source": src_name,
                "document_id": chunk.get("document_id"),
                "excerpt": chunk["text"],
                "corpus_version": vector_store.version,
                "section": sec_name,
                "page": page_num,
                "retrieval_score": round(chunk["hybrid_score"], 2) if "hybrid_score" in chunk else None
            })

        compressed_context = "\n\n".join(context_snippets)

        # Step 5: Grounded Personalized Generation
        target_role = (student_twin or {}).get("target_role") or "Unspecified"


        # Build detailed prompt for Gemini/NVIDIA/Groq LLM call
        llm_prompt = f"""You are CareerTwin AI Advisor, an expert personalized AI career and academic mentor for engineering students.
Use only the supplied career library for factual requirements. Flag missing evidence and avoid placement predictions.
Target Career Role: {target_role}
{kg_context}

User Question: {user_query}

Retrieved Knowledge Base Context:
{compressed_context if compressed_context else "No external documents retrieved."}

Formatting & Structure Guidelines:
- Structure your response using clear Markdown headings (###), bold key terms (**text**), and organized bullet points (-).
- Always organize into 3 distinct sections:
  1. ### 🎯 Career & Domain Insight
  2. ### 📋 Recommended Action Plan
  3. ### 💡 Placement & Skill Impact
- Keep the response professional, concise, actionable, and encouraging.
"""

        # Call Live LLM Engine (Gemini / Groq)
        grounded_answer = self.generate_llm_response(llm_prompt) if retrieved_chunks else None
        if not grounded_answer:
            grounded_answer = ("### Career library\n" + retrieved_chunks[0]["text"] + kg_context
                               if retrieved_chunks else "No matching career notes. Try a specific role.")

        return {
            "query": user_query,
            "rewritten_query": rewritten_query,
            "answer": grounded_answer,
            "citations": citations,
            "retrieved_context": compressed_context,
            "advanced_rag_enabled": use_advanced_rag
        }

rag_engine = RAGEngine()

