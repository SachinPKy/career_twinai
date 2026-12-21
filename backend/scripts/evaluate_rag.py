import sys
from pathlib import Path

# Add backend directory to sys.path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from services.rag_evaluator import rag_evaluator

def main():
    print("[INFO] Running RAG Benchmarking, A/B Testing & Ablation Study...")
    res = rag_evaluator.evaluate_system_ab_testing()
    
    print("\n--- System A/B Benchmarks ---")
    for item in res["ab_comparison"]:
        print(f"\n{item['system']}:")
        print(f"  Recall@K: {item['recall_at_k']} | Precision@K: {item['precision_at_k']} | MRR: {item['mrr']}")
        print(f"  Faithfulness: {item['faithfulness']} | Groundedness: {item['groundedness']} | Latency: {item['latency_ms']} ms")

    print("\n--- Ablation Study Results ---")
    for item in res["ablation_study"]:
        print(f"  * {item['configuration']}: MRR = {item['mrr']}, Faithfulness = {item['faithfulness']}")

if __name__ == "__main__":
    main()
