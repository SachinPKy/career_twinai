import os
import joblib
import numpy as np
from typing import Dict, Any, List, Tuple
from sklearn.ensemble import RandomForestClassifier, GradientBoostingClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, precision_score, recall_score, f1_score, confusion_matrix
from sklearn.preprocessing import StandardScaler, LabelEncoder
from sklearn.model_selection import train_test_split

class MLEngine:
    """
    Advanced Machine Learning Engine & Explainable AI (XAI) Module.
    Trains, compares, and evaluates multiple ML algorithms (Random Forest, Gradient Boosting, Logistic Regression).
    Provides prediction probabilities, metrics (Accuracy, Precision, Recall, F1, Confusion Matrix), and feature importance explanations.
    """
    FEATURE_NAMES = [
        "cgpa", "python", "sql", "aws", "react", "java", "linux", "power_bi", "flutter", "docker"
    ]

    def __init__(self):
        self.models: Dict[str, Any] = {}
        self.scaler = StandardScaler()
        self.label_encoder = LabelEncoder()
        self.evaluation_results: Dict[str, Any] = {}
        self.training_metadata: Dict[str, Any] = {}
        self.is_trained = False

    def generate_synthetic_dataset(self, n_samples: int = 1200) -> Tuple[np.ndarray, np.ndarray]:
        np.random.seed(42)
        roles = [
            "Data Analyst", "Full Stack Developer", "Cloud Engineer",
            "Machine Learning Engineer", "Cybersecurity Analyst",
            "Backend Developer", "Mobile App Developer", "DevOps Engineer"
        ]
        X = []
        y = []

        for _ in range(n_samples):
            target_role = np.random.choice(roles)
            cgpa = round(np.random.uniform(6.0, 9.8), 2)
            
            python = np.random.randint(10, 60)
            sql = np.random.randint(10, 60)
            aws = np.random.randint(10, 60)
            react = np.random.randint(10, 60)
            java = np.random.randint(10, 60)
            linux = np.random.randint(10, 60)
            power_bi = np.random.randint(10, 60)
            flutter = np.random.randint(10, 60)
            docker = np.random.randint(10, 60)

            if target_role == "Data Analyst":
                python, sql, power_bi = np.random.randint(70, 98), np.random.randint(70, 98), np.random.randint(65, 95)
            elif target_role == "Full Stack Developer":
                react, python, sql = np.random.randint(70, 98), np.random.randint(60, 90), np.random.randint(60, 90)
            elif target_role == "Cloud Engineer":
                aws, linux, docker = np.random.randint(70, 98), np.random.randint(65, 98), np.random.randint(60, 90)
            elif target_role == "Machine Learning Engineer":
                python, sql = np.random.randint(80, 100), np.random.randint(65, 95)
            elif target_role == "Cybersecurity Analyst":
                linux, aws = np.random.randint(75, 99), np.random.randint(55, 85)
            elif target_role == "Backend Developer":
                java, sql = np.random.randint(75, 99), np.random.randint(70, 95)
            elif target_role == "Mobile App Developer":
                flutter, python = np.random.randint(75, 100), np.random.randint(45, 85)
            elif target_role == "DevOps Engineer":
                docker, linux, aws = np.random.randint(75, 100), np.random.randint(70, 98), np.random.randint(65, 95)

            X.append([cgpa, python, sql, aws, react, java, linux, power_bi, flutter, docker])
            y.append(target_role)

        return np.array(X), np.array(y)

    def train_and_evaluate_all(self):
        X, y = self.generate_synthetic_dataset(n_samples=1500)
        
        # Keep the holdout representative across all generated role labels.
        X_train, X_test, y_train, y_test = train_test_split(
            X, y, test_size=0.2, random_state=42, stratify=y
        )

        y_train_enc = self.label_encoder.fit_transform(y_train)
        y_test_enc = self.label_encoder.transform(y_test)

        X_train_scaled = self.scaler.fit_transform(X_train)
        X_test_scaled = self.scaler.transform(X_test)

        # Define 3 ML Algorithms
        algo_definitions = {
            "Random Forest": RandomForestClassifier(n_estimators=100, max_depth=10, random_state=42),
            "Gradient Boosting": GradientBoostingClassifier(n_estimators=80, max_depth=5, random_state=42),
            "Logistic Regression": LogisticRegression(max_iter=500, random_state=42)
        }

        eval_summary = {}

        for name, clf in algo_definitions.items():
            clf.fit(X_train_scaled, y_train_enc)
            y_pred = clf.predict(X_test_scaled)

            acc = float(accuracy_score(y_test_enc, y_pred))
            prec = float(precision_score(y_test_enc, y_pred, average='weighted', zero_division=0))
            rec = float(recall_score(y_test_enc, y_pred, average='weighted', zero_division=0))
            f1 = float(f1_score(y_test_enc, y_pred, average='weighted', zero_division=0))
            cm = confusion_matrix(y_test_enc, y_pred).tolist()

            eval_summary[name] = {
                "accuracy": round(acc * 100, 2),
                "precision": round(prec * 100, 2),
                "recall": round(rec * 100, 2),
                "f1_score": round(f1 * 100, 2),
                "confusion_matrix": cm
            }
            self.models[name] = clf

        self.evaluation_results = eval_summary
        self.is_trained = True
        self.training_metadata = {
            "dataset_source": "synthetic",
            "sample_count": int(len(X)),
            "training_count": int(len(X_train)),
            "holdout_count": int(len(X_test)),
            "split_strategy": "stratified holdout (80/20), random_state=42",
            "feature_names": list(self.FEATURE_NAMES),
            "target_classes": self.label_encoder.classes_.tolist(),
            "limitations": "Metrics measure recovery of synthetic labeling rules; they are not evidence of real-world placement accuracy. Validate on consented, representative student outcomes before deployment.",
        }
        return eval_summary

    def predict_career_with_xai(self, student_data: Dict[str, Any]) -> Dict[str, Any]:
        if not self.is_trained:
            self.train_and_evaluate_all()

        rf_model = self.models.get("Random Forest")
        
        # Extract features
        skills = [s.lower() for s in student_data.get("skills", [])]
        skill_map = {
            "python": 85 if "python" in skills else 30,
            "sql": 80 if "sql" in skills else 25,
            "aws": 80 if "aws" in skills else 20,
            "react": 85 if "react" in skills else 20,
            "java": 85 if "java" in skills else 25,
            "linux": 80 if "linux" in skills else 30,
            "power_bi": 80 if "power bi" in skills or "power_bi" in skills else 15,
            "flutter": 85 if "flutter" in skills else 20,
            "docker": 85 if "docker" in skills else 20,
        }
        cgpa = float(student_data.get("cgpa", 7.5))

        feature_vector = np.array([[
            cgpa,
            skill_map["python"],
            skill_map["sql"],
            skill_map["aws"],
            skill_map["react"],
            skill_map["java"],
            skill_map["linux"],
            skill_map["power_bi"],
            skill_map["flutter"],
            skill_map["docker"]
        ]])

        scaled_vec = self.scaler.transform(feature_vector)
        probs = rf_model.predict_proba(scaled_vec)[0]

        predictions = []
        for idx, prob in enumerate(probs):
            role_name = self.label_encoder.inverse_transform([idx])[0]
            predictions.append({
                "role": role_name,
                "confidence": round(float(prob) * 100, 1)
            })

        predictions.sort(key=lambda x: x["confidence"], reverse=True)

        # Calculate Explainable AI (XAI) Feature Importance Attribution
        raw_importances = rf_model.feature_importances_
        feature_explanations = []
        for fname, fval, imp in zip(self.FEATURE_NAMES, feature_vector[0], raw_importances):
            feature_explanations.append({
                "feature": fname,
                "value": float(fval),
                "importance_contribution": round(float(imp) * 100, 2),
                "impact": "POSITIVE" if fval > 60 else "NEUTRAL"
            })
        feature_explanations.sort(key=lambda x: x["importance_contribution"], reverse=True)

        return {
            "top_predictions": predictions[:5],
            "recommended_role": predictions[0]["role"],
            "confidence": predictions[0]["confidence"],
            "explainable_ai": {
                "summary": f"Recommended '{predictions[0]['role']}' based on highest feature correlations in your skill profile.",
                "feature_contributions": feature_explanations[:5]
            }
        }

ml_engine = MLEngine()
