import sys
from pathlib import Path

# Add backend directory to sys.path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from services.ml_engine import ml_engine

def main():
    print("[INFO] Training and evaluating ML models (Random Forest, Gradient Boosting, Logistic Regression)...")
    results = ml_engine.train_and_evaluate_all()
    
    print("\n[SUCCESS] ML Model Training & Evaluation Complete! Results:")
    for algo, metrics in results.items():
        print(f"\n--- Algorithm: {algo} ---")
        print(f"  * Accuracy:  {metrics['accuracy']}%")
        print(f"  * Precision: {metrics['precision']}%")
        print(f"  * Recall:    {metrics['recall']}%")
        print(f"  * F1-Score:  {metrics['f1_score']}%")

if __name__ == "__main__":
    main()
