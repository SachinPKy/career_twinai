import networkx as nx
from typing import List, Dict, Any, Optional

class KnowledgeGraphService:
    """
    CareerTwin NetworkX Knowledge Graph Engine.
    Models career requirements and suggested skill prerequisites.
    Provides graph-aware prerequisite validation and sequence path generation.
    """
    def __init__(self):
        self.graph = nx.DiGraph()

    def build_graph(self, careers: List[Dict[str, Any]], skills: List[Dict[str, Any]], prerequisites: List[Dict[str, Any]]):
        self.graph.clear()
        
        # Add Skill Entities
        for s in skills:
            sname = s["name"]
            self.graph.add_node(sname, type="SKILL", category=s.get("category"), level=s.get("level"))

        # Add Career Entities & CAREER -> REQUIRES -> SKILL relationships
        for c in careers:
            title = c["title"]
            self.graph.add_node(title, type="CAREER", category=c.get("category"), salary=c.get("typical_salary"))
            for req in c.get("required_skills", []):
                self.graph.add_node(req, type="SKILL")
                self.graph.add_edge(title, req, relation="REQUIRES")

        # Add SKILL -> PREREQUISITE_OF -> SKILL relationships
        for p in prerequisites:
            prereq = p["prerequisite"]
            target = p["target"]
            self.graph.add_node(prereq, type="SKILL")
            self.graph.add_node(target, type="SKILL")
            self.graph.add_edge(prereq, target, relation="PREREQUISITE_OF")

    def get_prerequisites_for_skill(self, skill: str) -> List[str]:
        """Return all direct and indirect prerequisites required before learning target skill."""
        if skill not in self.graph:
            return []
        
        seen = {skill}
        ordered = []
        def visit(node):
            for source, _, attrs in self.graph.in_edges(node, data=True):
                if attrs.get("relation") == "PREREQUISITE_OF" and source not in seen:
                    seen.add(source)
                    visit(source)
                    ordered.append(source)
        visit(skill)
        return ordered

    def question_context(self, query: str) -> list[dict]:
        """Provide a traceable graph source when the question names a target skill."""
        import re
        if not re.search(r"\b(before|prerequisites?|prior|first|sequence|order|start|roadmap|pre.?requisites?)\b",query,re.I):
            return []
        documents = []
        for skill, attrs in self.graph.nodes(data=True):
            if attrs.get("type") != "SKILL" or not re.search(
                    r"(?<![\w+#])"+re.escape(skill)+r"(?![\w+#])",query,re.I):
                continue
            path = self.get_prerequisites_for_skill(skill)
            if path:
                documents.append({"document_id":"prerequisites.json","text":
                    f"Suggested learning order for {skill} in the campus library: " + " → ".join(path+[skill]),
                    "metadata":{"title":f"Learning order for {skill}", "section":"prerequisites.json",
                                "source":"prerequisites.json"}, "source_type":"graph"})
        return documents[:3]

    def validate_learning_sequence(self, current_skills: List[str], missing_skills: List[str]) -> List[Dict[str, Any]]:
        """
        Graph-aware learning sequence generator.
        Re-orders missing skills so that prerequisites are mastered before advanced skills.
        """
        curr_set = set(s.lower() for s in current_skills)
        sequenced = []

        for skill in missing_skills:
            prereqs = self.get_prerequisites_for_skill(skill)
            unmet_prereqs = [p for p in prereqs if p.lower() not in curr_set]
            
            sequenced.append({
                "skill": skill,
                "unmet_prerequisites": unmet_prereqs,
                "is_ready_to_learn": len(unmet_prereqs) == 0,
                "priority_reason": f"Prerequisites met! Ready to learn {skill}" if len(unmet_prereqs) == 0 else f"Must learn {', '.join(unmet_prereqs)} first before starting {skill}"
            })

        # Sort so ready-to-learn skills come first
        sequenced.sort(key=lambda x: (not x["is_ready_to_learn"], len(x["unmet_prerequisites"])))
        return sequenced

    def export_graph_data(self) -> Dict[str, Any]:
        """Export graph nodes and edges format for UI visual rendering."""
        nodes = []
        edges = []
        for node, attrs in self.graph.nodes(data=True):
            nodes.append({
                "id": node,
                "label": node,
                "type": attrs.get("type", "CONCEPT"),
                "category": attrs.get("category", "")
            })
        for u, v, attrs in self.graph.edges(data=True):
            edges.append({
                "source": u,
                "target": v,
                "relation": attrs.get("relation", "CONNECTED")
            })
        return {"nodes": nodes, "edges": edges}

knowledge_graph_service = KnowledgeGraphService()
