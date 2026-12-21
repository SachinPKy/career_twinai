import os
import re
import hashlib
import json
import urllib.request
import numpy as np
from typing import List

class EmbeddingProvider:
    """
    Modular Embedding Provider abstraction.
    Integrates NVIDIA NIM 'nvidia/nemotron-3-embed-1b' high-dimensional API embeddings,
    with SentenceTransformers & deterministic feature hashing fallbacks.
    """
    def __init__(self, provider_type: str = "local"):
        self.provider_type = provider_type
        self.dim = 2048
        self._st_model = None
        # Never switch between incompatible embedding spaces within one index.
        self.mode = "feature-hash-v2"

        if os.getenv("NVIDIA_API_KEY") and os.getenv("USE_NVIDIA_EMBEDDINGS", "false").lower() == "true":
            self.mode = "nemotron-3-embed-1b"
        elif os.getenv("USE_SENTENCE_TRANSFORMERS", "false").lower() == "true":
            try:
                from sentence_transformers import SentenceTransformer
                self._st_model = SentenceTransformer("all-MiniLM-L6-v2")
                self.dim = 384
                self.mode = "all-MiniLM-L6-v2"
                print("[EmbeddingProvider] Successfully loaded SentenceTransformer ('all-MiniLM-L6-v2').")
            except Exception as e:
                print(f"[EmbeddingProvider] SentenceTransformer skipped: {e}.")

    def _call_nvidia_embedding(self, text: str, purpose: str) -> List[float]:
        """Calls NVIDIA NIM API for 'nvidia/nemotron-3-embed-1b' 2048-dim embeddings."""
        api_key = os.getenv("NVIDIA_API_KEY")
        if not api_key:
            return []

        try:
            url = "https://integrate.api.nvidia.com/v1/embeddings"
            payload = json.dumps({
                "input": [text[:2048]],
                "model": "nvidia/nemotron-3-embed-1b",
                "input_type": purpose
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
            with urllib.request.urlopen(req, timeout=6) as resp:
                data = json.loads(resp.read().decode('utf-8'))
                emb = data.get('data', [{}])[0].get('embedding', [])
                if emb and len(emb) == 2048:
                    return emb
        except Exception as e:
            print(f"[EmbeddingProvider] NVIDIA Nemotron embedding call failed ({e}). Using fallback.")
        return []

    def _hash_embed(self, text: str) -> List[float]:
        """Deterministic feature hashing embedder."""
        tokens = re.findall(r'\w+', text.lower())
        vec = np.zeros(self.dim, dtype=np.float32)
        if not tokens:
            return vec.tolist()

        for token in tokens:
            idx = int.from_bytes(hashlib.blake2b(token.encode(), digest_size=8).digest(), 'little') % self.dim
            vec[idx] += 1.0

        for i in range(len(tokens) - 1):
            bigram = f"{tokens[i]}_{tokens[i+1]}"
            idx = int.from_bytes(hashlib.blake2b(bigram.encode(), digest_size=8).digest(), 'little') % self.dim
            vec[idx] += 1.5

        norm = np.linalg.norm(vec)
        if norm > 0:
            vec = vec / norm
        return vec.tolist()

    def get_embedding(self, text: str, purpose: str = "query") -> List[float]:
        if self.mode == "nemotron-3-embed-1b":
            result = self._call_nvidia_embedding(text, purpose)
            if not result:
                raise RuntimeError("Remote embedding service unavailable")
            return result
        if self._st_model is not None:
            return self._st_model.encode(text).tolist()
        return self._hash_embed(text)

    def get_embeddings_batch(self, texts: List[str]) -> List[List[float]]:
        results = []
        for t in texts:
            results.append(self.get_embedding(t, "passage"))
        return results

embedding_provider = EmbeddingProvider()
