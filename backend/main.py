import os
import sys
from pathlib import Path

# Add backend directory to sys.path
sys.path.insert(0, str(Path(__file__).resolve().parent))

from fastapi import FastAPI, Depends
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from dotenv import load_dotenv

# Load environment variables
load_dotenv()

from services.model_service import model_service
from services.ml_engine import ml_engine
from services.ingestion_service import ingestion_service
from services.knowledge_graph_service import knowledge_graph_service
from services.vector_store import vector_store
from services.embedding_provider import embedding_provider
from services.langgraph_rag_engine import langgraph_rag_engine
from routers import students, opportunities, recommendations, ai_rag, ml_research, certificates, twin_simulator
import json
from services.access import authorize
from routers import campus, portfolio, classrooms, alerts
from services.web_alerts import worker

app = FastAPI(
    title="CareerTwin AI Digital Twin & Guidance Platform API",
    description="FastAPI Backend for CareerTwin Educational Digital Twin, Advanced RAG, Machine Learning Engine, Knowledge Graph, Skill Gap Analysis, and Academic Benchmarks.",
    version="2.0.0",
    docs_url="/docs",
    redoc_url="/redoc"
)

# Configure CORS Middleware
development_origins = [
    "http://localhost:3000",
    "http://localhost:5210",
    "http://127.0.0.1:5210",
    "http://localhost:8000",
    "http://127.0.0.1:8000",
    "http://10.0.2.2:8000",
]
configured_frontend_origins = [
    origin.strip().rstrip("/")
    for origin in os.getenv("FRONTEND_URL", "").split(",")
    if origin.strip()
]
origins = configured_frontend_origins or development_origins

app.add_middleware(
    CORSMiddleware,
    allow_origins=origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# The health and diagnostic routes below contain no personal records.
app.include_router(campus.router)
app.include_router(portfolio.router)
app.include_router(classrooms.router)
app.include_router(alerts.router)


@app.on_event("startup")
def start_notifications():
    if alerts.enabled():
        worker.start()


@app.on_event("shutdown")
def stop_notifications():
    worker.close()


for module in (students, opportunities, recommendations, ai_rag, ml_research, certificates, twin_simulator):
    app.include_router(module.router, dependencies=[Depends(authorize)])

@app.on_event("startup")
def startup_init():
    print("[INFO] Initializing CareerTwin Advanced AI/ML & Knowledge Engine...")
    # Synthetic model comparison is run on demand by the research router.

    # Ingest Career Knowledge into Vector Store & Knowledge Graph
    BASE_DIR = Path(__file__).resolve().parent
    careers_file = BASE_DIR / "data" / "career_knowledge" / "careers.json"
    skills_file = BASE_DIR / "data" / "career_knowledge" / "skills.json"
    prereqs_file = BASE_DIR / "data" / "career_knowledge" / "prerequisites.json"

    if careers_file.exists():
        with open(careers_file, 'r', encoding='utf-8') as f:
            careers = json.load(f)
        with open(skills_file, 'r', encoding='utf-8') as f:
            skills_data = json.load(f).get("skills", [])
        with open(prereqs_file, 'r', encoding='utf-8') as f:
            prerequisites = json.load(f)

        try:
            ingestion_service.ingest_json_knowledge(careers, category_label="Career Roles")
        except RuntimeError:
            print("Embedding model unavailable. Rebuilding the entire index with local hashing.")
            embedding_provider.mode = "feature-hash-v2"
            embedding_provider._st_model = None
            embedding_provider.dim = 2048
            vector_store.chunks.clear()
            ingestion_service.ingest_json_knowledge(careers, category_label="Career Roles")
        knowledge_graph_service.build_graph(careers, skills_data, prerequisites)
        print("[SUCCESS] Vector Store & NetworkX Knowledge Graph initialized.")

@app.get("/api/health", tags=["Health"])
def health_check():
    """Return backend operational status and ML model state."""
    return {
        "status": "healthy",
        "backend": "FastAPI 2.0 (AI/ML/RAG Architecture)",
        "ml_model": model_service.model_status_message,
        "advanced_ai_engine": "Active" if vector_store.chunks else "No career notes",
        "application": "CareerTwin",
        "web": (web_build / "index.html").is_file()
    }

@app.get("/api/system/status", tags=["Health"])
def system_status():
    """Safe operational diagnostics for the demo dashboard (never returns API keys)."""
    configured = lambda name: bool(os.getenv(name, "").strip())
    embedding_mode = embedding_provider.mode
    return {
        "status": "healthy",
        "providers": {
            "gemini": {"configured": configured("GEMINI_API_KEY")},
            "grok": {"configured": configured("GROK_API_KEY") or configured("XAI_API_KEY")},
            "groq": {"configured": configured("GROQ_API_KEY")},
            "nvidia_nim": {"configured": configured("NVIDIA_API_KEY")},
        },
        "retrieval": {
            "vector_chunks_loaded": len(vector_store.chunks),
            "corpus_version": vector_store.version,
            "embedding_mode": embedding_mode,
            "embedding_dimensions": embedding_provider.dim,
            "knowledge_graph_nodes": knowledge_graph_service.graph.number_of_nodes(),
            "knowledge_graph_edges": knowledge_graph_service.graph.number_of_edges(),
            "langgraph_available": langgraph_rag_engine._graph is not None,
        },
        "career_model": {
            "pickle_model_loaded": model_service.ml_mode,
            "model_status": model_service.model_status_message,
            "synthetic_benchmark_trained": ml_engine.is_trained,
            "benchmark_sample_count": ml_engine.training_metadata.get("sample_count", 0),
        },
    }

# A single local origin can serve the compiled Flutter app and the API.
web_build = Path(__file__).resolve().parents[1] / "build" / "web"
if (web_build / "main.dart.js").is_file():
    app.mount("/", StaticFiles(directory=web_build, html=True), name="client")

if __name__ == "__main__":
    import uvicorn
    port = int(os.getenv("PORT", 8000))
    uvicorn.run("main:app", host="0.0.0.0", port=port, reload=True)
