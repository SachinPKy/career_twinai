"""Evaluate source retrieval on the draft questions, separately from generation."""
import json
from pathlib import Path
from time import perf_counter

from services.embedding_provider import embedding_provider
from services.knowledge_graph_service import knowledge_graph_service
from services.vector_store import vector_store

QUESTIONS = Path(__file__).resolve().parents[1] / "data" / "rag_evaluation" / "questions.json"


class RAGEvaluator:
    def evaluate_system_ab_testing(self) -> dict:
        k = 3
        examples = json.loads(QUESTIONS.read_text(encoding="utf-8"))
        by_method = {method: [] for method in ["Cosine", "BM25", "Hybrid", "Hybrid + graph"]}
        for item in examples:
            expected = set(item["expected_sources"])
            if not expected:
                continue
            query = item["question"]
            start = perf_counter()
            rows = vector_store.hybrid_search(query, top_k=len(vector_store.chunks))
            graph = knowledge_graph_service.question_context(query)
            elapsed = round(1000 * (perf_counter() - start), 2)
            # Score all rankings from the same query embedding, without calling a generator.
            ranks = {
                "Cosine": sorted(rows, key=lambda row: row["similarity"], reverse=True),
                "BM25": sorted(rows, key=lambda row: (-row["bm25"], row["document_id"])),
                "Hybrid": rows,
                "Hybrid + graph": graph or rows,
            }
            for method, ranking in ranks.items():
                score = {"Cosine":"similarity", "BM25":"bm25"}.get(method, "hybrid_score")
                ids = [r["document_id"] for r in ranking
                       if r.get("source_type") == "graph" or r.get(score, 0) > 0][:k]
                hits = [i for i, source in enumerate(ids, 1) if source in expected]
                by_method[method].append({
                    "id": item["id"], "expected": sorted(expected), "retrieved": ids,
                    "recall": len(expected.intersection(ids)) / len(expected),
                    "rr": 1 / hits[0] if hits else 0,
                    "combined_retrieval_ms": elapsed,
                })
        results = []
        for method, rows in by_method.items():
            if rows:
                results.append({
                    "method": method,
                    "recall_at_k": round(sum(row["recall"] for row in rows)/len(rows),4),
                    "mrr_at_k": round(sum(row["rr"] for row in rows)/len(rows),4),
                    "questions": rows,
                })
        return {
            "status": "retrieval_only" if results else "not_measured",
            "k": k, "evaluation_size": len(by_method["Hybrid"]),
            "corpus_version": vector_store.version,
            "embedding_mode": embedding_provider.mode,
            "retrieval_comparison": results,
            "generation_quality": "not_measured",
            "message": "Draft source retrieval exercise only. Inspect retrieved IDs per question. "
                       "No answer quality, fairness or placement outcome benchmark has been run.",
            "ab_comparison": [], "ablation_study": [],
        }


rag_evaluator = RAGEvaluator()
