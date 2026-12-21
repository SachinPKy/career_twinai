class StudentProfile {
  final String uid;
  final String email;
  final String displayName;
  final String
      careerPath; // Full Stack, Web Development, Cloud Computing, Machine Learning
  final double currentGpa;
  final double targetGpa;
  final double weeklyStudyHours;
  final double certPrepHours;
  final int stressLevel; // 1-10 scale
  final int currentSemesterNum; // 1 to 8
  final String departmentName;
  final String phoneNumber;
  final String githubUrl;
  final String linkedinUrl;
  final String location;
  final String applicantRole;
  final String collegeName;
  final String batchName;
  // Recording an experience does not grade the student's mastery.
  final List<String> listedSkills;
  List<String> get skillNames {
    final names = <String, String>{};
    for (final skill in [
      ...listedSkills,
      ...skillProficiencies.entries.where((e) => e.value > 0).map((e) => e.key)
    ]) {
      if (skill.trim().isNotEmpty)
        names[skill.trim().toLowerCase()] = skill.trim();
    }
    return names.values.toList()..sort();
  }

  final List<String> completedSkillIds;
  final List<String> completedDailyTaskIds;
  final Map<String, int>
      skillProficiencies; // e.g. {"Frontend": 3, "Backend": 2, ...}

  String get name => displayName.isEmpty ? 'Student' : displayName;
  final String admissionNo;
  String get rollNumber => admissionNo.isEmpty ? uid : admissionNo;
  String get department =>
      departmentName.isEmpty ? 'Add your department' : departmentName;
  String get batch => batchName;
  String get semester => "Semester $currentSemesterNum";
  double get cgpa => currentGpa;
  int get activeBacklogs => 0;
  bool get isProfileComplete =>
      departmentName.trim().isNotEmpty &&
      collegeName.trim().isNotEmpty &&
      batchName.trim().isNotEmpty &&
      careerPath.trim().isNotEmpty;

  StudentProfile({
    required this.uid,
    this.admissionNo = '',
    required this.email,
    required this.displayName,
    required this.careerPath,
    this.currentGpa = 0,
    this.targetGpa = 0,
    this.weeklyStudyHours = 0,
    this.certPrepHours = 0,
    this.stressLevel = 0,
    this.currentSemesterNum = 1,
    this.departmentName = "",
    this.phoneNumber = "",
    this.githubUrl = "",
    this.linkedinUrl = "",
    this.location = "",
    this.applicantRole = "",
    this.collegeName = "",
    this.batchName = "",
    this.listedSkills = const [],
    List<String>? completedSkillIds,
    List<String>? completedDailyTaskIds,
    Map<String, int>? skillProficiencies,
  })  : completedSkillIds = completedSkillIds ?? [],
        completedDailyTaskIds = completedDailyTaskIds ?? [],
        skillProficiencies = skillProficiencies ?? {};

  StudentProfile copyWith({
    String? uid,
    String? email,
    String? displayName,
    String? careerPath,
    double? currentGpa,
    double? targetGpa,
    double? weeklyStudyHours,
    double? certPrepHours,
    int? stressLevel,
    int? currentSemesterNum,
    String? departmentName,
    String? phoneNumber,
    String? githubUrl,
    String? linkedinUrl,
    String? location,
    String? applicantRole,
    String? collegeName,
    String? batchName,
    List<String>? listedSkills,
    List<String>? completedSkillIds,
    List<String>? completedDailyTaskIds,
    Map<String, int>? skillProficiencies,
  }) {
    return StudentProfile(
      uid: uid ?? this.uid,
      admissionNo: admissionNo,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      careerPath: careerPath ?? this.careerPath,
      currentGpa: currentGpa ?? this.currentGpa,
      targetGpa: targetGpa ?? this.targetGpa,
      weeklyStudyHours: weeklyStudyHours ?? this.weeklyStudyHours,
      certPrepHours: certPrepHours ?? this.certPrepHours,
      stressLevel: stressLevel ?? this.stressLevel,
      currentSemesterNum: currentSemesterNum ?? this.currentSemesterNum,
      departmentName: departmentName ?? this.departmentName,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      githubUrl: githubUrl ?? this.githubUrl,
      linkedinUrl: linkedinUrl ?? this.linkedinUrl,
      location: location ?? this.location,
      applicantRole: applicantRole ?? this.applicantRole,
      collegeName: collegeName ?? this.collegeName,
      batchName: batchName ?? this.batchName,
      listedSkills: listedSkills ?? this.listedSkills,
      completedSkillIds: completedSkillIds ?? List.from(this.completedSkillIds),
      completedDailyTaskIds:
          completedDailyTaskIds ?? List.from(this.completedDailyTaskIds),
      skillProficiencies:
          skillProficiencies ?? Map.from(this.skillProficiencies),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'id': uid,
      'email': email,
      'displayName': displayName,
      'name': displayName,
      'careerPath': careerPath,
      'target_role': careerPath,
      'currentGpa': currentGpa,
      'cgpa': currentGpa,
      'targetGpa': targetGpa,
      'weeklyStudyHours': weeklyStudyHours,
      'certPrepHours': certPrepHours,
      'stressLevel': stressLevel,
      'currentSemesterNum': currentSemesterNum,
      'current_semester': currentSemesterNum,
      'departmentName': departmentName,
      'department': departmentName,
      'phoneNumber': phoneNumber,
      'githubUrl': githubUrl,
      'linkedinUrl': linkedinUrl,
      'location': location,
      'applicantRole': applicantRole,
      'collegeName': collegeName,
      'batch': batchName,
      'profileComplete': isProfileComplete,
      'completedSkillIds': completedSkillIds,
      'completedDailyTaskIds': completedDailyTaskIds,
      'skillProficiencies': skillProficiencies,
      'skills': skillNames,
      'skill_levels': skillProficiencies.map((skill, level) =>
          MapEntry(skill, level > 5 ? level : (level * 20).clamp(0, 100))),
    };
  }

  factory StudentProfile.fromMap(Map<String, dynamic> map, String uid) {
    return StudentProfile(
      uid: uid,
      admissionNo: (map['admissionNo'] ?? '').toString(),
      email: map['email'] ?? '',
      displayName: map['displayName'] ?? map['name'] ?? 'Student',
      careerPath: (map['careerPath'] ?? map['target_role'] ?? '').toString(),
      currentGpa: (map['currentGpa'] ?? map['cgpa'] ?? 0).toDouble(),
      targetGpa: (map['targetGpa'] ?? 0).toDouble(),
      weeklyStudyHours: (map['weeklyStudyHours'] ?? 0).toDouble(),
      certPrepHours: (map['certPrepHours'] ?? 0).toDouble(),
      stressLevel: (map['stressLevel'] ?? 0).toInt(),
      currentSemesterNum:
          (map['currentSemesterNum'] ?? map['current_semester'] ?? 1).toInt(),
      departmentName:
          (map['departmentName'] ?? map['department'] ?? '').toString(),
      phoneNumber: (map['phoneNumber'] ?? map['phone'] ?? '').toString(),
      githubUrl: (map['githubUrl'] ?? map['github'] ?? '').toString(),
      linkedinUrl: (map['linkedinUrl'] ?? map['linkedin'] ?? '').toString(),
      location: (map['location'] ?? '').toString(),
      applicantRole:
          (map['applicantRole'] ?? map['target_role'] ?? '').toString(),
      collegeName: (map['collegeName'] ?? map['college_name'] ?? '').toString(),
      batchName: (map['batch'] ?? map['batchName'] ?? '').toString(),
      listedSkills: (map['skills'] as List? ?? []).whereType<String>().toList(),
      completedSkillIds: List<String>.from(map['completedSkillIds'] ?? []),
      completedDailyTaskIds:
          List<String>.from(map['completedDailyTaskIds'] ?? []),
      skillProficiencies: {
        for (final e
            in ((map['skillProficiencies'] ?? map['skill_levels']) as Map? ??
                    {})
                .entries)
          if (e.key is String && e.value is num && (e.value as num).isFinite)
            e.key as String: (e.value as num).toInt(),
      },
    );
  }
}
