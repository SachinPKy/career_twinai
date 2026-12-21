import sys
from pathlib import Path

# Add backend to sys.path
sys.path.insert(0, str(Path(__file__).resolve().parent))

import json
from services.langgraph_rag_engine import langgraph_rag_engine
from services.rag_engine import rag_engine
from services.rag_evaluator import rag_evaluator

def test_langgraph_rag():
    print("--- 1. Testing LangGraph Graph Topology ---")
    topo = langgraph_rag_engine.get_graph_topology()
    print("Graph topology engine:", topo["engine"])
    print("LangGraph package available:", topo["langgraph_available"])
    print("Nodes count:", len(topo["nodes"]))

    print("\n--- 2. Testing LangGraph Execution ---")
    sample_twin = {
        "name": "Devika S",
        "target_role": "Full Stack Developer",
        "skills": {"JavaScript": 4, "React": 3, "HTML": 4},
        "skill_gap": ["Node.js", "Docker"]
    }
    res = langgraph_rag_engine.run("What skills and prerequisite steps do I need for Docker?", student_twin=sample_twin)
    print("Execution Query:", res["query"])
    print("Rewritten Query:", res["rewritten_query"])
    print("Execution Trace:", res["graph_execution_trace"])
    print("Citations Count:", len(res["citations"]))
    print("Is Grounded:", res["is_grounded"])
    print("\nAnswer Snippet:\n", res["answer"][:300])

    print("\n--- 3. Testing RAG Engine Integration ---")
    rag_res = rag_engine.generate_personalized_rag_response("How do I become a Full Stack Developer?", student_twin=sample_twin, use_langgraph=True)
    print("RAG Response LangGraph Enabled:", rag_res.get("langgraph_enabled"))
    print("Execution Trace:", rag_res.get("graph_execution_trace"))

    print("\n--- 4. Testing RAG Evaluator A/B Benchmarks ---")
    eval_res = rag_evaluator.evaluate_system_ab_testing()
    print("A/B Comparison Systems Evaluated:", [sys_item["system"] for sys_item in eval_res["ab_comparison"]])
    print("[SUCCESS] All LangGraph RAG tests completed successfully!")

if __name__ == "__main__":
    test_langgraph_rag()
