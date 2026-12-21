import sys
import json
from pathlib import Path

# Add backend directory to sys.path
BASE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BASE_DIR))

from services.ingestion_service import ingestion_service
from services.knowledge_graph_service import knowledge_graph_service

def main():
    print("[INFO] Ingesting Knowledge Base into Vector Store & Knowledge Graph...")
    
    careers_file = BASE_DIR / "data" / "career_knowledge" / "careers.json"
    skills_file = BASE_DIR / "data" / "career_knowledge" / "skills.json"
    prereqs_file = BASE_DIR / "data" / "career_knowledge" / "prerequisites.json"

    with open(careers_file, 'r', encoding='utf-8') as f:
        careers = json.load(f)
    with open(skills_file, 'r', encoding='utf-8') as f:
        skills_data = json.load(f).get("skills", [])
    with open(prereqs_file, 'r', encoding='utf-8') as f:
        prerequisites = json.load(f)

    # 1. Ingest into Vector Store
    n_chunks = ingestion_service.ingest_json_knowledge(careers, category_label="Career Roles")
    print(f"[SUCCESS] Indexed {n_chunks} career document chunks into Vector Database.")

    # 2. Build NetworkX Knowledge Graph
    knowledge_graph_service.build_graph(careers, skills_data, prerequisites)
    print(f"[SUCCESS] Built Knowledge Graph with {knowledge_graph_service.graph.number_of_nodes()} nodes and {knowledge_graph_service.graph.number_of_edges()} directed edges.")

if __name__ == "__main__":
    main()
