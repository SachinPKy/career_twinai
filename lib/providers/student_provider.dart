import '../services/portfolio_service.dart';
import 'package:flutter/material.dart';
import '../models/student_profile.dart';
import '../models/simulation.dart';
import '../models/mentor.dart';
import '../services/firestore_service.dart';
import '../services/cloud_function_service.dart';

import '../models/job_role.dart';
import '../services/opportunity_match.dart';
import '../services/career_guidance_service.dart';

import '../services/api_service.dart';

class StudentProvider with ChangeNotifier {
  final FirestoreService _firestoreService = FirestoreService();
  final CloudFunctionService _cloudFunctionService = CloudFunctionService();
  final CareerGuidanceService _guidanceService = CareerGuidanceService();
  final ApiService _apiService = ApiService();

  Map<String, dynamic>? _backendDigitalTwin;
  Map<String, dynamic>? _backendRecommendations;
  List<dynamic> _backendPredictedRoles = [];
  bool _isLoadingBackendData = false;

  Map<String, dynamic>? get backendDigitalTwin => _backendDigitalTwin;
  Map<String, dynamic>? get backendRecommendations => _backendRecommendations;
  List<dynamic> get backendPredictedRoles => _backendPredictedRoles;
  Map<String, dynamic>? get backendKnowledgeGraph => null;
  bool get isLoadingBackendData => _isLoadingBackendData;

  SkillGapAnalysis? _skillGapAnalysis;
  String? _aiRoadmapText;
  bool _isLoadingAiRoadmap = false;

  SkillGapAnalysis? get skillGapAnalysis => _skillGapAnalysis;
  String? get aiRoadmapText => _aiRoadmapText;
  bool get isLoadingAiRoadmap => _isLoadingAiRoadmap;
  List<JobRole> _roles = const [];
  List<JobRole> get availableJobRoles => _roles;
  bool roleLibraryFailed = false;

  StudentProfile _profile = StudentProfile(
    uid: '',
    email: '',
    displayName: '',
    careerPath: '',
  );

  SimulationResult? _latestSimulation;
  List<Mentor> _matchedMentors = [];
  bool _isSimulating = false;
  bool _isMatchingMentors = false;

  StudentProfile get profile => _profile;
  SimulationResult? get latestSimulation => _latestSimulation;
  List<Mentor> get matchedMentors => _matchedMentors;
  bool get isSimulating => _isSimulating;
  bool get isMatchingMentors => _isMatchingMentors;

  // Selected Career Path
  String get selectedPath => _profile.careerPath;

  StudentProvider() {
    loadRoleLibrary();
  }

  Future<void> loadRoleLibrary() async {
    try {
      final catalog = await RoleCatalog.load();
      _roles = [
        for (final role in catalog.roles) JobRole.fromMap(role, role['id'])
      ];
      roleLibraryFailed = false;
      _recalculateGuidance();
    } catch (_) {
      roleLibraryFailed = true;
    }
    if (!_closed) notifyListeners();
  }

  bool _closed = false;
  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }

  void _recalculateGuidance() {
    _skillGapAnalysis = null;
    for (final role in _roles) {
      if (keyOf(role.title) == keyOf(_profile.careerPath)) {
        _skillGapAnalysis = _guidanceService.calculateSkillGap(_profile, role);
        return;
      }
    }
  }

  Future<void> selectJobRole(JobRole role) => _commitProfile(
      _profile.copyWith(careerPath: role.title, applicantRole: role.title));

  Future<void> rateListedSkill(String skill, int level) async {
    final key = canonical(skill);
    final listed = _profile.skillNames;
    final name = listed.where((s) => canonical(s) == key).firstOrNull;
    if (name == null || level < 0 || level > 5) {
      throw StateError('Review your listed skills.');
    }
    final ratings = Map<String, int>.from(_profile.skillProficiencies)
      ..removeWhere((k, _) => canonical(k) == key);
    if (level > 0) ratings[name] = level;
    await _commitProfile(
        _profile.copyWith(listedSkills: listed, skillProficiencies: ratings));
  }

  Future<void> fetchAiRoadmap() async {
    final gap = _skillGapAnalysis;
    if (gap == null || _isLoadingAiRoadmap) return;
    _isLoadingAiRoadmap = true;
    notifyListeners();

    try {
      final text = await _guidanceService.generateAiRoadmap(gap);
      if (identical(gap, _skillGapAnalysis)) _aiRoadmapText = text;
    } catch (e) {
      if (identical(gap, _skillGapAnalysis))
        _aiRoadmapText = 'Unable to generate AI Roadmap. Please try again.';
    } finally {
      _isLoadingAiRoadmap = false;
      notifyListeners();
    }
  }

  Future<void> loadStudentProfile(String uidOrUsername,
      {bool requireEnrollment = false}) async {
    final lookupId = uidOrUsername.trim();
    if (lookupId.isEmpty) return;
    _backendDigitalTwin = null;
    _backendRecommendations = null;
    _backendPredictedRoles = [];
    if (_profile.uid != lookupId) {
      _latestSimulation = null;
      _matchedMentors = [];
      _aiRoadmapText = null;
    }
    if (_profile.uid != lookupId) {
      _profile = StudentProfile(
          uid: lookupId, email: '', displayName: '', careerPath: '');
    }
    _recalculateGuidance();
    notifyListeners();
    StudentProfile? saved;
    try {
      saved = await _firestoreService.getStudentProfile(lookupId);
    } catch (_) {
      if (requireEnrollment) rethrow;
    }
    if (requireEnrollment && saved == null)
      throw StateError(
          'Could not open your profile. Sign in again to finish setup.');
    if (_profile.uid != lookupId) return;
    if (saved != null) _profile = saved;
    _aiRoadmapText = null;
    _recalculateGuidance();
    notifyListeners();
    fetchBackendData(lookupId);
  }

  int _fetchGeneration = 0;
  Future<void> fetchBackendData(String studentId) async {
    if (_profile.uid != studentId) return;
    final generation = ++_fetchGeneration;
    _isLoadingBackendData = true;
    _backendDigitalTwin = null;
    _backendRecommendations = null;
    _backendPredictedRoles = [];
    notifyListeners();

    try {
      final twin = await _apiService.getDigitalTwin(studentId);
      if (_profile.uid != studentId || generation != _fetchGeneration) return;
      _backendDigitalTwin = twin;
      _isLoadingBackendData = false;
      notifyListeners();
      final recs = await _apiService.getRecommendations(studentId);
      if (generation != _fetchGeneration || _profile.uid != studentId) return;
      if (recs != null) {
        _backendRecommendations = recs;
      }

      final preds = await _apiService.predictCareer(studentId);
      if (_profile.uid == studentId &&
          generation == _fetchGeneration &&
          preds != null &&
          preds['predicted_roles'] != null) {
        _backendPredictedRoles = preds['predicted_roles'];
      }
    } catch (e) {
      debugPrint('Error fetching backend data: $e');
    } finally {
      if (generation == _fetchGeneration && _profile.uid == studentId) {
        _isLoadingBackendData = false;
        notifyListeners();
      }
    }
  }

  Future<void> addActivityToBackend(
      String studentId, Map<String, dynamic> activityData) async {
    final result = await _apiService.addActivity(studentId, activityData);
    if (result != null) {
      await fetchBackendData(studentId);
    }
  }

  Future<int> updateStudentDetails({
    Map<String, dynamic>? resume,
    required String displayName,
    required String phoneNumber,
    required String departmentName,
    required String collegeName,
    required String batchName,
    required String applicantRole,
    required String githubUrl,
    required String linkedinUrl,
    required String location,
    required double currentGpa,
    required int semester,
    List<String>? listedSkills,
    Map<String, int>? skillProficiencies,
  }) async {
    final updated = _profile.copyWith(
      listedSkills: listedSkills,
      skillProficiencies: skillProficiencies,
      displayName: displayName,
      phoneNumber: phoneNumber,
      departmentName: departmentName,
      collegeName: collegeName,
      batchName: batchName,
      applicantRole: applicantRole,
      careerPath: applicantRole,
      githubUrl: githubUrl,
      linkedinUrl: linkedinUrl,
      location: location,
      currentGpa: currentGpa,
      currentSemesterNum: semester,
    );
    if (resume == null) {
      await _commitProfile(updated);
      return 0;
    }
    final fields = updated.toMap();
    final approved = updated.skillNames.map(canonical).toSet();
    final result = await PortfolioService.resumeProfile({
      ...resume,
      'entries': [
        for (final record in (resume['entries'] as List).cast<RecordMap>())
          {
            ...record,
            'skillsEarned': words(record['skillsEarned'])
                .where((s) => approved.contains(canonical(s)))
                .toList()
          }
      ],
      'profile': {
        for (final key in [
          'displayName',
          'phoneNumber',
          'collegeName',
          'departmentName',
          'batch',
          'careerPath',
          'githubUrl',
          'linkedinUrl',
          'location',
          'currentGpa',
          'currentSemesterNum',
          'skills',
          'skillProficiencies'
        ])
          key: fields[key]
      }
    });
    if (_profile.uid == updated.uid) _applySaved(updated);
    return result['skipped'] as int;
  }

  Future<void> _commitProfile(StudentProfile updated) async {
    if (updated.uid.isEmpty) throw StateError('Sign in again to save.');
    await _firestoreService.saveStudentProfileStrict(updated);
    if (_profile.uid != updated.uid) return;
    _applySaved(updated);
  }

  void _applySaved(StudentProfile updated) {
    _profile = updated;
    _recalculateGuidance();
    _aiRoadmapText = null;
    fetchBackendData(updated.uid);
  }

  Future<void> updateAcademicSetup({
    required int currentSemesterNum,
    required String departmentName,
    required String targetRole,
    required double currentGpa,
    required double targetGpa,
    required double dailyHours,
  }) async {
    await _commitProfile(_profile.copyWith(
      currentSemesterNum: currentSemesterNum,
      departmentName: departmentName,
      applicantRole: targetRole,
      careerPath: targetRole,
      currentGpa: currentGpa,
      targetGpa: targetGpa,
      weeklyStudyHours: dailyHours * 7,
    ));
  }

  void updateMetrics({
    double? currentGpa,
    double? weeklyStudyHours,
    double? certPrepHours,
    int? stressLevel,
  }) {
    _profile = _profile.copyWith(
      currentGpa: currentGpa ?? _profile.currentGpa,
      weeklyStudyHours: weeklyStudyHours ?? _profile.weeklyStudyHours,
      certPrepHours: certPrepHours ?? _profile.certPrepHours,
      stressLevel: stressLevel ?? _profile.stressLevel,
    );
    _firestoreService.saveStudentProfile(_profile);
    runSimulation();
    notifyListeners();
  }

  /// Feature 4 & 5: Run GPA Impact & Workload Simulator
  Future<void> runSimulation() async {
    _isSimulating = true;
    notifyListeners();

    try {
      final result = await _cloudFunctionService.predictGpaImpact(
        currentGpa: _profile.currentGpa,
        weeklyStudyHours: _profile.weeklyStudyHours,
        certPrepHours: _profile.certPrepHours,
        stressLevel: _profile.stressLevel,
        activeSkillsCount: _profile.completedSkillIds.length,
      );
      _latestSimulation = result;
    } catch (e) {
      // Handled via fallback inside CloudFunctionService
    } finally {
      _isSimulating = false;
      notifyListeners();
    }
  }

  /// Feature 6: Mentor Match Engine
  Future<void> findMatchedMentors() async {
    _isMatchingMentors = true;
    notifyListeners();

    try {
      final Map<String, int> profs = _profile.skillProficiencies;
      final List<int> vector = [
        profs['Frontend'] ?? 3,
        profs['Backend'] ?? 2,
        profs['Cloud'] ?? 1,
        profs['ML'] ?? 0,
        profs['DevOps'] ?? 1,
      ];

      final mentors =
          await _cloudFunctionService.matchMentors(skillVector: vector);
      _matchedMentors = mentors;
    } catch (e) {
      // Handled inside service
    } finally {
      _isMatchingMentors = false;
      notifyListeners();
    }
  }

  void toggleSkillCompletion(String skillId) {
    final List<String> currentSkills = List.from(_profile.completedSkillIds);
    if (currentSkills.contains(skillId)) {
      currentSkills.remove(skillId);
    } else {
      currentSkills.add(skillId);
    }
    _profile = _profile.copyWith(completedSkillIds: currentSkills);
    _recalculateGuidance();
    _firestoreService.saveStudentProfile(_profile);
    runSimulation();
    notifyListeners();
  }
}
