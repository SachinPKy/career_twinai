import '../models/resume_model.dart';
import '../models/student_profile.dart';

class ResumeBuilderService {
  /// Start from student-entered data. Activity history is loaded separately.
  ResumeData fromRecords(StudentProfile p) {
    final skills = p.skillNames;
    final role =
        p.applicantRole.trim().isEmpty ? p.careerPath : p.applicantRole;
    return ResumeData(
      fullName: p.displayName,
      applicantTitle: role,
      email: p.email,
      phone: p.phoneNumber,
      location: p.location,
      githubUrl: p.githubUrl,
      linkedinUrl: p.linkedinUrl,
      summary: '',
      careerObjective: '',
      collegeName: p.collegeName,
      degree: p.departmentName,
      department: p.departmentName,
      batch: p.batchName,
      cgpa: p.currentGpa,
      targetRole: role,
      academicNote: '',
      educationList: [
        if (p.collegeName.isNotEmpty || p.departmentName.isNotEmpty)
          EducationEntry(
              degreeTitle: p.departmentName,
              institution: p.collegeName,
              yearRange: p.batchName,
              scoreMetric: p.currentGpa > 0 ? 'CGPA ${p.currentGpa} / 10' : '')
      ],
      skillsMatrix: [
        if (skills.isNotEmpty)
          CategorizedSkill(category: 'Skills', skills: skills)
      ],
      strengthsList: [],
      projects: [],
      experiences: [],
      groupedCertifications: [],
      trainingList: [],
      achievementsList: [],
      hackathonsList: [],
      softSkillsList: [],
      personalDetails: PersonalDetails(
          dob: '',
          fatherName: '',
          nationality: '',
          languages: '',
          permanentAddress: '',
          relocate: ''),
      declaration:
          Declaration(statement: '', place: '', date: '', signName: ''),
    );
  }

  /// Creates a populated demo resume while preferring any real profile values.
  /// Demonstration details are visibly marked in the editor and exported PDF.
  ResumeData generateDefaultResume(StudentProfile profile) {
    final roleTitle = profile.applicantRole.trim().isNotEmpty
        ? profile.applicantRole.trim()
        : profile.careerPath.trim();
    final name = profile.displayName.trim().isNotEmpty
        ? profile.displayName.trim()
        : 'Arjun Nair';
    final role = roleTitle.isNotEmpty ? roleTitle : 'Software Developer';
    final department = profile.departmentName.trim().isNotEmpty
        ? profile.departmentName.trim()
        : 'Computer Science & Engineering';
    final college = profile.collegeName.trim().isNotEmpty
        ? profile.collegeName.trim()
        : 'Example Engineering College, Kerala';
    final batch = profile.batchName.trim().isNotEmpty
        ? profile.batchName.trim()
        : '2023 – 2027';
    final cgpa = profile.currentGpa > 0 ? profile.currentGpa : 8.42;
    final actualSkills = profile.skillNames.toSet();
    const demoSkills = <String, List<String>>{
      'Programming': ['Python', 'Java', 'SQL', 'JavaScript'],
      'Web & Backend': ['Flutter', 'React', 'REST APIs', 'FastAPI'],
      'Data & Tools': ['Pandas', 'Scikit-learn', 'Git', 'Firebase'],
    };
    final skills = demoSkills.entries
        .map((entry) => CategorizedSkill(
              category: entry.key,
              skills: {
                ...entry.value,
                ...actualSkills.where((skill) =>
                    skill.toLowerCase().contains(entry.key.toLowerCase())),
              }.toList()
                ..sort(),
            ))
        .toList();
    for (final skill in actualSkills) {
      if (!skills.any((group) => group.skills.contains(skill))) {
        skills.first.skills.add(skill);
      }
    }

    return ResumeData(
      containsSampleData: true,
      fullName: name,
      applicantTitle: roleTitle.isNotEmpty ? roleTitle : 'Aspiring $role',
      email: profile.email.trim().isNotEmpty
          ? profile.email.trim()
          : 'arjun.nair@example.com',
      phone: profile.phoneNumber.trim().isNotEmpty
          ? profile.phoneNumber.trim()
          : '+91 90000 00000',
      location: profile.location.trim().isNotEmpty
          ? profile.location.trim()
          : 'Thrissur, Kerala',
      githubUrl: profile.githubUrl.trim().isNotEmpty
          ? profile.githubUrl.trim()
          : 'github.com/sample-student',
      linkedinUrl: profile.linkedinUrl.trim().isNotEmpty
          ? profile.linkedinUrl.trim()
          : 'linkedin.com/in/sample-student',
      summary:
          'Engineering student focused on $role, with a sample portfolio of academic projects and coursework. This demonstration profile shows how skills and experience can be presented; replace sample claims with your verified details.',
      careerObjective:
          'Seeking an entry-level $role opportunity to apply engineering fundamentals, contribute to practical projects, and continue developing professional skills.',
      collegeName: college,
      degree: 'B.Tech – $department',
      department: department,
      batch: batch,
      cgpa: cgpa,
      targetRole: role,
      academicNote:
          'Sample academic record for preview only. Replace with verified semester results.',
      educationList: [
        EducationEntry(
          degreeTitle: 'B.Tech – $department',
          institution: college,
          yearRange: batch,
          scoreMetric: 'CGPA: ${cgpa.toStringAsFixed(2)} / 10 (sample)',
        ),
        EducationEntry(
          degreeTitle: 'Higher Secondary – Science',
          institution: 'Sample Senior Secondary School, Kerala',
          yearRange: '2023',
          scoreMetric: '92% (sample)',
        ),
        EducationEntry(
          degreeTitle: 'Secondary School',
          institution: 'Sample High School, Kerala',
          yearRange: '2021',
          scoreMetric: '94% (sample)',
        ),
      ],
      skillsMatrix: skills,
      strengthsList: [
        StrengthEntry(
          title: 'Application Development (sample)',
          description:
              'Built academic mobile and web prototypes using Flutter, REST APIs, and cloud data services.',
        ),
        StrengthEntry(
          title: 'Data Analysis (sample)',
          description:
              'Applied Python data tools to clean datasets, explore trends, and communicate findings.',
        ),
      ],
      projects: [
        ResumeProject(
          title: 'CareerTwin – Student Career Readiness (sample project)',
          subtitle: 'Flutter · FastAPI · Firebase · scikit-learn',
          techStack: 'Flutter, Dart, FastAPI, Python, Firebase',
          bullets: [
            'Created a student profile and activity-history prototype with a career readiness dashboard.',
            'Integrated API-based career guidance and a rule-based skills-gap view; model results use synthetic benchmark data.',
          ],
        ),
        ResumeProject(
          title: 'Course Planner (sample project)',
          subtitle: 'Python · SQL · Data visualization',
          techStack: 'Python, SQL, Pandas',
          bullets: [
            'Designed a sample course tracking workflow to organize learning goals and completion progress.',
          ],
        ),
      ],
      experiences: [
        ExperienceEntry(
          role: 'Software Development Intern – Sample Experience',
          duration: '4 weeks (sample)',
          bullets: [
            'Assisted with API integration and interface implementation in a supervised training project.',
            'Used Git for version control and documented work for a small project team.',
          ],
        ),
      ],
      groupedCertifications: [
        GroupedCertification(
          issuer: 'Sample learning providers – demo entries',
          certifications: [
            'Python for Data Analysis (sample; not verified)',
            'Introduction to Cloud Computing (sample; not verified)',
            'Web Application Development Workshop (sample; not verified)',
          ],
        ),
      ],
      trainingList: [
        'Full-Stack Development Training – sample 6-week program; replace with actual provider, dates, and duration.',
      ],
      achievementsList: [
        'Completed a sample academic project demonstrating API and app integration.',
        'Participated in a sample department-level technical presentation.',
      ],
      hackathonsList: [
        'Campus Innovation Hackathon – sample participation entry; replace with actual event and result.',
      ],
      softSkillsList: [
        'Problem Solving',
        'Communication',
        'Teamwork',
        'Time Management',
      ],
      personalDetails: PersonalDetails(
        dob: '',
        fatherName: '',
        nationality: 'Indian (sample)',
        languages: 'English, Malayalam (sample)',
        permanentAddress: 'Kerala, India (sample)',
        relocate: 'Open to relocation (sample)',
      ),
      declaration: Declaration(
        statement: '',
        place: 'Thrissur, Kerala (sample)',
        date: '',
        signName: name,
      ),
    );
  }
}
