import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/student_profile.dart';
import '../models/skill_tree.dart';
import '../models/college.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Fetch list of colleges from Firestore "colleges" collection
  Future<List<College>> getColleges() async {
    try {
      final snapshot = await _db
          .collection('colleges')
          .get()
          .timeout(const Duration(seconds: 5));
      if (snapshot.docs.isEmpty) throw StateError('No colleges listed');
      return snapshot.docs.map((doc) => College.fromFirestore(doc)).toList();
    } catch (e) {
      // Fallback default list if offline or network error
      return [
        College(id: 'JECC', name: 'Jyothi Engineering College', code: 'JECC'),
        College(
            id: 'MACE',
            name: 'Mar Athanasius College of Engineering, Kothamangalam',
            code: 'MACE'),
        College(
            id: 'GECT',
            name: 'Government Engineering College, Thrissur',
            code: 'GECT'),
      ];
    }
  }

  // Save/Update Student Profile in both 'users' and 'students' collections in Firebase Firestore
  Future<void> saveStudentProfile(StudentProfile profile) async {
    try {
      await saveStudentProfileStrict(profile);
    } catch (e) {
      // Local fallback in memory handled via Provider
    }
  }

  /// Save a student profile and surface failures to forms that must confirm persistence.
  Future<void> saveStudentProfileStrict(StudentProfile profile) async {
    final data = profile.toMap();
    final batch = _db.batch();
    batch.set(_db.collection('users').doc(profile.uid), data,
        SetOptions(mergeFields: data.keys.toList()));
    batch.set(_db.collection('students').doc(profile.uid), data,
        SetOptions(mergeFields: data.keys.toList()));
    await batch.commit();
  }

  // Get Student Profile from Firebase Firestore
  Future<StudentProfile?> getStudentProfile(String uid) async {
    final doc = await _db
        .collection('students')
        .doc(uid)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 12));
    if (!doc.exists || doc.data() == null) return null;
    return StudentProfile.fromMap(doc.data()!, uid);
  }

  // Fetch Skill Tree for chosen path
  Future<CareerPathSkillTree> getSkillTreeForPath(String careerPath) async {
    try {
      final querySnapshot = await _db
          .collection('career_paths')
          .where('title', isEqualTo: careerPath)
          .limit(1)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        final data = querySnapshot.docs.first.data();
        final List rawSkills = data['skills'] ?? [];
        final skills = rawSkills
            .map((s) => SkillNode.fromMap(Map<String, dynamic>.from(s)))
            .toList();

        return CareerPathSkillTree(
          pathId: querySnapshot.docs.first.id,
          title: data['title'] ?? careerPath,
          description: data['description'] ?? '',
          iconName: data['iconName'] ?? 'code',
          skills: skills,
        );
      }
    } catch (e) {
      return _getFallbackSkillTree(careerPath);
    }
    return _getFallbackSkillTree(careerPath);
  }

  /// Default extracted skill trees for the 4 IT paths
  CareerPathSkillTree _getFallbackSkillTree(String careerPath) {
    switch (careerPath) {
      case 'Cloud Computing':
        return CareerPathSkillTree(
          pathId: 'cloud_path',
          title: 'Cloud Computing',
          description:
              'Master cloud architecture, containerization, CI/CD, and DevOps practices.',
          iconName: 'cloud',
          skills: [
            SkillNode(
              id: 'c1',
              title: 'Linux Fundamentals & Shell Scripting',
              category: 'Infrastructure',
              description:
                  'Bash automation, file permissions, process management, SSH.',
              difficulty: 'Beginner',
              estimatedHours: 15,
            ),
            SkillNode(
              id: 'c2',
              title: 'Docker & Containerization',
              category: 'DevOps',
              description:
                  'Dockerfile composition, multi-stage builds, Docker Compose.',
              difficulty: 'Beginner',
              estimatedHours: 20,
            ),
            SkillNode(
              id: 'c3',
              title: 'AWS Core Services (EC2, S3, IAM, VPC)',
              category: 'Cloud Infrastructure',
              description:
                  'Virtual servers, cloud storage, security policies, networking.',
              difficulty: 'Intermediate',
              estimatedHours: 35,
            ),
            SkillNode(
              id: 'c4',
              title: 'Kubernetes Orchestration',
              category: 'DevOps',
              description:
                  'Pods, deployments, services, ingress controllers, Helm charts.',
              difficulty: 'Advanced',
              estimatedHours: 40,
            ),
            SkillNode(
              id: 'c5',
              title: 'Terraform Infrastructure as Code',
              category: 'DevOps',
              description:
                  'Declarative cloud provisioning, state management, modules.',
              difficulty: 'Intermediate',
              estimatedHours: 25,
            ),
          ],
        );

      case 'Machine Learning':
        return CareerPathSkillTree(
          pathId: 'ml_path',
          title: 'Machine Learning',
          description:
              'Build data pipelines, train models, and master ML engineering workflows.',
          iconName: 'psychology',
          skills: [
            SkillNode(
              id: 'm1',
              title: 'Python for Data Analysis (NumPy & Pandas)',
              category: 'Data Engineering',
              description:
                  'Data wrangling, feature extraction, tabular analysis.',
              difficulty: 'Beginner',
              estimatedHours: 20,
            ),
            SkillNode(
              id: 'm2',
              title: 'Classical Machine Learning (Scikit-Learn)',
              category: 'Modeling',
              description:
                  'Linear regression, decision trees, random forests, clustering.',
              difficulty: 'Intermediate',
              estimatedHours: 30,
            ),
            SkillNode(
              id: 'm3',
              title: 'SQL & Database Querying',
              category: 'Data Engineering',
              description:
                  'Complex joins, aggregation, indexing, window functions.',
              difficulty: 'Beginner',
              estimatedHours: 15,
            ),
            SkillNode(
              id: 'm4',
              title: 'Deep Learning with PyTorch',
              category: 'Deep Learning',
              description:
                  'Neural networks, CNNs, Transformers, model training loops.',
              difficulty: 'Advanced',
              estimatedHours: 45,
            ),
            SkillNode(
              id: 'm5',
              title: 'MLOps & Model Deployment',
              category: 'Deployment',
              description:
                  'REST API wrapping (FastAPI/Flask), model monitoring, MLflow.',
              difficulty: 'Intermediate',
              estimatedHours: 25,
            ),
          ],
        );

      case 'Web Development':
        return CareerPathSkillTree(
          pathId: 'web_path',
          title: 'Web Development',
          description:
              'Construct modern, high-performance responsive web applications.',
          iconName: 'web',
          skills: [
            SkillNode(
              id: 'w1',
              title: 'Modern HTML5 & Semantic Web',
              category: 'Frontend',
              description:
                  'Accessibility (a11y), SEO tags, semantic structure.',
              difficulty: 'Beginner',
              estimatedHours: 10,
            ),
            SkillNode(
              id: 'w2',
              title: 'CSS3, Modern Layouts & Tailwind CSS',
              category: 'Frontend',
              description:
                  'Flexbox, Grid, keyframe animations, utility classes.',
              difficulty: 'Beginner',
              estimatedHours: 15,
            ),
            SkillNode(
              id: 'w3',
              title: 'JavaScript (ES6+) & Async Programming',
              category: 'Frontend',
              description:
                  'Promises, Async/Await, Fetch API, Closures, Modules.',
              difficulty: 'Intermediate',
              estimatedHours: 25,
            ),
            SkillNode(
              id: 'w4',
              title: 'React / Vue.js Framework Architecture',
              category: 'Frontend',
              description:
                  'Component lifecycles, state management, hooks, router.',
              difficulty: 'Intermediate',
              estimatedHours: 35,
            ),
            SkillNode(
              id: 'w5',
              title: 'Web Performance & Core Web Vitals',
              category: 'Optimization',
              description:
                  'Lighthouse metrics, code splitting, lazy loading, caching.',
              difficulty: 'Advanced',
              estimatedHours: 20,
            ),
          ],
        );

      case 'Full Stack Development':
      default:
        return CareerPathSkillTree(
          pathId: 'fs_path',
          title: 'Full Stack Development',
          description: 'End-to-end full stack software development lifecycle.',
          iconName: 'layers',
          skills: [
            SkillNode(
              id: 'fs1',
              title: 'Frontend Frameworks (React / Next.js)',
              category: 'Frontend',
              description: 'UI components, Server Components, client state.',
              difficulty: 'Intermediate',
              estimatedHours: 30,
            ),
            SkillNode(
              id: 'fs2',
              title: 'Node.js Backend & REST APIs',
              category: 'Backend',
              description:
                  'Express server, middleware, authentication, error handling.',
              difficulty: 'Intermediate',
              estimatedHours: 25,
            ),
            SkillNode(
              id: 'fs3',
              title: 'PostgreSQL & Relational DB Design',
              category: 'Database',
              description:
                  'Schema modeling, migrations, indexing, transactions.',
              difficulty: 'Intermediate',
              estimatedHours: 20,
            ),
            SkillNode(
              id: 'fs4',
              title: 'Git, GitHub Actions & CI/CD Pipelines',
              category: 'DevOps',
              description:
                  'Branch strategies, pull request workflows, automated deployment.',
              difficulty: 'Beginner',
              estimatedHours: 15,
            ),
            SkillNode(
              id: 'fs5',
              title: 'System Design & Scalable Architecture',
              category: 'Architecture',
              description:
                  'Caching (Redis), load balancers, rate limiting, microservices.',
              difficulty: 'Advanced',
              estimatedHours: 35,
            ),
          ],
        );
    }
  }
}
