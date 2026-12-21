# CareerTwin classroom demonstration

## Demonstrate with three accounts

Run `.\demo.cmd` from the project root. Open [the local app](http://localhost:8000/) in separate browser profiles or sign out between accounts. Follow the [classroom walkthrough](README.md#a-classroom-walkthrough) with volunteers or project team members. Use fictional career details for a public demonstration.

1. Create two classes as Mentor1. Ask one student to join both and add the same Mentor2 to each by verified email.
2. Have the student enter skills, set a target and record a completed activity. Enter a duration as a number and select its unit separately.
3. Open **Classes → All students** as Mentor2. Show both class names on one record. Compare it with a dated job posting. Inspect the skills, missing evidence and academic requirements. Change one requirement and explain what changed.
4. Have a mentor send feedback. Open **Profile → Messages** on the student account. Show how **Learn** and the opportunity planner turn feedback into a learning plan.
5. Leave one class and refresh the list. The other shared class still allows access. Leave both and refresh to show removal. Previously exported copies cannot be recalled.

## What the panel can inspect

| Question | Implementation | Important boundary |
| --- | --- | --- |
| Why did I match? | [Comparison logic](lib/services/opportunity_match.dart) normalises known aliases, checks cutoffs and closing dates separately, and connects each skill to dated activity records. | A listed skill and supporting work are distinct. Neither establishes mastery. Unknown requirements outside the form are omitted. |
| What should I do next? | [Planner](lib/views/planner/opportunity_screen.dart) visits prerequisites first, skips known skills, budgets four hours per exercise and allows students to change weekly hours. | The budget is a planning assumption. Checking a task off has no effect on skill ratings. |
| How did you select a workshop? | [Workshop planner](lib/views/recruiter/workshop_planner.dart) represents each student's missing topics as a bit mask, groups identical masks and examines all allowed topic combinations. | The scenario assumes everyone acquires every selected skill. It cannot estimate attendance, learning or offers. |
| What does the advisor retrieve? | [Ingestion](backend/services/ingestion_service.py) turns [career notes](backend/data/career_knowledge/careers.json) into chunks. [SQLite index](backend/services/vector_store.py) caches public notes and vectors in `backend/.cache/career-index.sqlite3`. Search combines 55% nonnegative cosine with 45% normalised BM25. [Graph traversal](backend/services/knowledge_graph_service.py) supplies prerequisite context. [LangGraph](backend/services/langgraph_rag_engine.py) coordinates the answer. | The local feature hash is a lexical representation. For a prerequisite question such as “What comes before Docker?” inspect the returned excerpt from [the prerequisite list](backend/data/career_knowledge/prerequisites.json). A citation alone cannot establish answer accuracy. |
| Is there ML? | A [separate classifier](backend/scripts/train_model.py) can be fitted to 1,000 synthetic profiles. The [readiness rubric](backend/services/readiness_service.py) combines academic and experience signals. | The rules for a vacancy run independently of the classifier. Synthetic scores, illustrative salaries and simulations cannot predict hiring. |

### Workshop objective

For each consenting student who passes all recorded non-skill checks, let M be their set of missing required skills. For a proposed set of workshop topics T, **additional matches** counts students with a nonempty M wholly contained in T. **Reached** counts students for whom M and T overlap. The optimiser maximises additional matches first, then reach, then favours fewer topics. Manual selection permits comparison with other priorities. With 16 missing skills and a three-topic budget the maximum is 16 + 120 + 560 = 696 combinations. Larger skill sets use manual selection. This objective can favour students already close to qualifying. Review partial progress and offer a foundation track for those further behind.

**Why a frequency count can mislead.** Suppose four students lack both Python and SQL, while two others lack only Git. All six meet the academic cutoffs. A single Python workshop reaches four people but leaves each with a SQL gap. A Git workshop reaches two and could complete both profiles. With two topics, Python plus SQL could complete four. Ask the panel whether their priority is to reach the most students or to close the most complete sets of gaps. The answer depends on the purpose of the workshop.

### Reading the numbers responsibly

The student planner counts distinct required skills. The evidence count separately checks for an activity carrying the skill with a completion date no later than today. A title alone can be self-reported. A cleared cutoff only means the entered values pass that check.

The dashboard rubric allocates up to 20 points to CGPA, 30 to average self-ratings, 15 to courses and certifications, 15 to projects and hackathons, 10 to internships, 5 to workshops and 5 to placement practice. Missing inputs can contribute zero, and activity counts say little about quality. This makes the score sensitive to record completeness. Never rank applicants by this number. Use the underlying work and a human review.

## Project setup and access

Use the same Firebase project for the Flutter client, Firebase Authentication, Firestore and the backend Admin SDK. Enable Google and Email/Password. Configure authorised domains and keep the service account on the server. Allow HTTPS for a shared deployment. Localhost is accessible on the host machine only.

Use the Firebase account profile to sign in. The API creates the initial profile for a new UID. Existing personal profiles keep their data. Older project-wide privileges do not carry over. Accounts flagged for a compulsory legacy password change cannot enter the new flow until an operator resolves their account status. No roster, approval script or password export is used. Never send a password to the project team.

Only a verified account can use classes. A join code grants student membership after confirmation. Mentors receive academic and professional details, email, readiness and experience history. They cannot open private certificate files, daily plans or applications. Anyone with the join code can use it again, so share it only with the group. Sign out on shared devices. Use test data for exports. Keep personal information out of external AI prompts.

Run the [emulator tests](README.md#checking-the-student-workflow) before changing Firestore rules. Keep the emulator environment variable out of the running app’s terminal.

## Evidence to collect for a final-year defence

Agree on a protocol with a faculty supervisor before data collection. Use consent, pseudonymous IDs and a withdrawal process. Make participation independent of grades or access to placements.

| Research question | Comparison | What to report |
| --- | --- | --- |
| Does the planner help students read postings? | Give volunteers two comparable public postings. Alternate the order of manual review and CareerTwin. Have two independent reviewers label the criteria and resolve disagreements. | Median completion time, missed requirements, false matches and unknowns. Include examples where the tool failed. |
| Do workshop suggestions help? | Compare the suggested set with choosing the most frequently missing topics under the same budget. Have a mentor assess anonymised work before and after the workshop with the same rubric. | Additional potential matches, attendance, submitted projects and demonstrated skills after two weeks. Report missing follow-ups and who was left out. |
| Does retrieval improve advice? | Freeze the corpus version and an unseen, faculty-labelled question set. Compare cosine, BM25, hybrid and graph routing with the [retrieval evaluator](backend/services/rag_evaluator.py) at `GET /api/ml/rag-evaluation` using placement credentials. | Recall@3, reciprocal rank@3, per-question failures and separately rated answer support. The five [draft questions](backend/data/rag_evaluation/questions.json) are a development set. No generation benchmark has been established. |

Report sample sizes, denominators, uncertainty and opt-in bias. If the cohort is small, frame this as a usability pilot. A rise in recorded skills does not demonstrate a rise in hiring rates.
