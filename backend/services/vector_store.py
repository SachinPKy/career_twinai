import hashlib
import json
import math
import re
import sqlite3
from collections import Counter
from pathlib import Path
import numpy as np
from typing import List, Dict, Any, Optional
from services.embedding_provider import embedding_provider

class VectorChunk:
    def __init__(self, chunk_id: str, document_id: str, text: str, embedding: List[float], metadata: Dict[str, Any]):
        self.chunk_id = chunk_id
        self.document_id = document_id
        self.text = text
        self.embedding = np.array(embedding, dtype=np.float32)
        self.metadata = metadata

class VectorStore:
    """
    Vector Database Interface.
    Implements Cosine Similarity Vector Search with Metadata Filtering (Career, Skill, Difficulty, Content Type).
    """
    def __init__(self):
        self.chunks: Dict[str, VectorChunk] = {}
        self.version = ""
        self.index_path = Path(__file__).resolve().parents[1] / ".cache" / "career-index.sqlite3"

    def add_chunk(self, chunk_id: str, document_id: str, text: str, metadata: Optional[Dict[str, Any]] = None) -> VectorChunk:
        metadata = metadata or {}
        emb = embedding_provider.get_embedding(text, "passage")
        vc = VectorChunk(chunk_id=chunk_id, document_id=document_id, text=text, embedding=emb, metadata=metadata)
        self.chunks[chunk_id] = vc
        return vc

    def add_chunks_batch(self, chunks_data: List[Dict[str, Any]]):
        """Cache only public knowledge. Student questions never enter the index."""
        if not chunks_data:
            return
        text = json.dumps(chunks_data, sort_keys=True, ensure_ascii=False)
        version = hashlib.sha256((embedding_provider.mode + text).encode()).hexdigest()
        self.index_path.parent.mkdir(exist_ok=True)
        with sqlite3.connect(self.index_path) as db:
            db.execute("""CREATE TABLE IF NOT EXISTS corpus
                (version TEXT, chunk_id TEXT, content TEXT, vector BLOB,
                 PRIMARY KEY(version,chunk_id))""")
            rows = dict(db.execute("SELECT chunk_id,vector FROM corpus WHERE version=?", (version,)))
            pending = []
            for item in chunks_data:
                cid = item["chunk_id"]
                if cid in rows:
                    vector = np.frombuffer(rows[cid], dtype=np.float32)
                else:
                    vector = np.asarray(embedding_provider.get_embedding(item["text"], "passage"), dtype=np.float32)
                    pending.append((version, cid, json.dumps(item, ensure_ascii=False), vector.tobytes()))
                self.chunks[cid] = VectorChunk(cid, item["document_id"], item["text"], vector, item["metadata"])
            db.executemany("INSERT OR REPLACE INTO corpus VALUES (?, ?, ?, ?)", pending)
        self.version = version[:12]

    @staticmethod
    def _terms(text: str):
        return re.findall(r"[\w]+(?:\+\+|#|\.js)?", text.casefold())

    def hybrid_search(self, query: str, top_k: int = 4, metadata_filter=None) -> List[Dict[str, Any]]:
        """Full-corpus BM25 (k1=1.5, b=0.75) plus cosine similarity."""
        candidates = self.search(query, top_k=len(self.chunks), metadata_filter=metadata_filter)
        if not candidates:
            return []
        docs = [Counter(self._terms(d["text"])) for d in candidates]
        n = len(docs)
        avg = sum(sum(doc.values()) for doc in docs) / n or 1
        df = Counter(term for doc in docs for term in doc)
        terms = set(self._terms(query)) - {"what","the","and","for","how","are","in","to","i","is","a","can","do","of","my","with","skills"}
        for row, doc in zip(candidates, docs):
            k = 1.5 * (0.25 + 0.75 * sum(doc.values()) / avg)
            raw = sum(math.log(1 + (n - df[t] + 0.5) / (df[t] + 0.5)) *
                      (doc[t] * 2.5) / (doc[t] + k) for t in terms if doc[t])
            row["bm25"] = round(raw, 4)
            row["hybrid_score"] = round(0.55 * max(0, row["similarity"]) + 0.45 * raw / (raw + 2), 4)
        return sorted(candidates, key=lambda item: item["hybrid_score"], reverse=True)[:top_k]

    def search(
        self,
        query: str,
        top_k: int = 10,
        metadata_filter: Optional[Dict[str, Any]] = None
    ) -> List[Dict[str, Any]]:
        if not self.chunks:
            return []

        try:
            query_emb = np.array(embedding_provider.get_embedding(query), dtype=np.float32)
        except Exception:
            # A missing query vector disables the cosine contribution; BM25 still works.
            query_emb = np.zeros(embedding_provider.dim, dtype=np.float32)
        q_norm = np.linalg.norm(query_emb)

        results = []
        for cid, vc in self.chunks.items():
            # Apply Metadata Filtering
            if metadata_filter:
                match = True
                for fk, fv in metadata_filter.items():
                    if fv is not None and vc.metadata.get(fk) != fv:
                        match = False
                        break
                if not match:
                    continue

            # Cosine similarity
            c_norm = np.linalg.norm(vc.embedding)
            if q_norm > 0 and c_norm > 0:
                sim = float(np.dot(query_emb, vc.embedding) / (q_norm * c_norm))
            else:
                sim = 0.0

            results.append({
                "chunk_id": vc.chunk_id,
                "document_id": vc.document_id,
                "text": vc.text,
                "similarity": sim,
                "metadata": vc.metadata
            })

        # Sort by similarity descending
        results.sort(key=lambda x: x["similarity"], reverse=True)
        return results[:top_k]

vector_store = VectorStore()
