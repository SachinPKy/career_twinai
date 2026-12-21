class ResumeData {
  Map<String, String> additionalSections = {};

  /// True when one or more sections contain demonstration content that must
  /// be replaced before the resume is used for an application.
  bool containsSampleData;
  String fullName;
  String
      applicantTitle; // e.g. "Applicant – Probationary Officer, The South Indian Bank Ltd."
  String email;
  String phone;
  String location;
  String githubUrl;
  String linkedinUrl;
  String summary;
  String careerObjective;
  String collegeName;
  String degree;
  String department;
  String batch;
  double cgpa;
  String targetRole;
  String
      academicNote; // e.g. "No arrears or breaks in education. Consistent performance across all six semesters..."

  List<EducationEntry> educationList;
  List<CategorizedSkill> skillsMatrix;
  List<StrengthEntry> strengthsList;
  List<ResumeProject> projects;
  List<ExperienceEntry> experiences;
  List<GroupedCertification> groupedCertifications;
  List<String> trainingList;
  List<String> achievementsList;
  List<String> hackathonsList;
  List<String> softSkillsList;
  PersonalDetails personalDetails;
  Declaration declaration;

  ResumeData({
    this.containsSampleData = false,
    required this.fullName,
    required this.applicantTitle,
    required this.email,
    required this.phone,
    required this.location,
    required this.githubUrl,
    required this.linkedinUrl,
    required this.summary,
    required this.careerObjective,
    required this.collegeName,
    required this.degree,
    required this.department,
    required this.batch,
    required this.cgpa,
    required this.targetRole,
    required this.academicNote,
    required this.educationList,
    required this.skillsMatrix,
    required this.strengthsList,
    required this.projects,
    required this.experiences,
    required this.groupedCertifications,
    required this.trainingList,
    required this.achievementsList,
    required this.hackathonsList,
    required this.softSkillsList,
    required this.personalDetails,
    required this.declaration,
  });

  int get atsScore {
    var score = 0;
    if (fullName.trim().isNotEmpty) score += 10;
    if (email.trim().isNotEmpty) score += 10;
    if (phone.trim().isNotEmpty) score += 5;
    if (applicantTitle.trim().isNotEmpty) score += 10;
    if (summary.trim().length > 30 || careerObjective.trim().length > 30) {
      score += 15;
    }
    if (educationList.isNotEmpty) score += 15;
    if (skillsMatrix.any((group) => group.skills.isNotEmpty)) score += 15;
    if (projects.isNotEmpty) score += 10;
    if (experiences.isNotEmpty) score += 5;
    if (groupedCertifications.any((group) => group.certifications.isNotEmpty)) {
      score += 5;
    }
    return score.clamp(0, 100);
  }
}

class EducationEntry {
  String degreeTitle;
  String institution;
  String yearRange;
  String scoreMetric;

  EducationEntry({
    required this.degreeTitle,
    required this.institution,
    required this.yearRange,
    required this.scoreMetric,
  });
}

class CategorizedSkill {
  String category;
  List<String> skills;

  CategorizedSkill({
    required this.category,
    required this.skills,
  });
}

class StrengthEntry {
  String title;
  String description;

  StrengthEntry({
    required this.title,
    required this.description,
  });
}

class ResumeProject {
  String title;
  String subtitle;
  String techStack;
  List<String> bullets;

  ResumeProject({
    required this.title,
    required this.subtitle,
    required this.techStack,
    required this.bullets,
  });
}

class ExperienceEntry {
  String role;
  String duration;
  List<String> bullets;

  ExperienceEntry({
    required this.role,
    required this.duration,
    required this.bullets,
  });
}

class GroupedCertification {
  String issuer;
  List<String> certifications;

  GroupedCertification({
    required this.issuer,
    required this.certifications,
  });
}

class PersonalDetails {
  String dob;
  String fatherName;
  String nationality;
  String languages;
  String permanentAddress;
  String relocate;

  PersonalDetails({
    required this.dob,
    required this.fatherName,
    required this.nationality,
    required this.languages,
    required this.permanentAddress,
    required this.relocate,
  });
}

class Declaration {
  String statement;
  String place;
  String date;
  String signName;

  Declaration({
    required this.statement,
    required this.place,
    required this.date,
    required this.signName,
  });
}
