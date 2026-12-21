import '../models/resume_model.dart';
import 'opportunity_match.dart';

/// Preserve the precision in the source. A month is not a known day.
String experienceDates(RecordMap row) {
  final end = (row['completionDate'] ?? row['date'] ?? '').toString();
  final original = (row['dateLabel'] ?? '').toString();
  final range = end.isNotEmpty
      ? [if ((row['startDate'] ?? '') != '') row['startDate'], end].join(' – ')
      : original.isNotEmpty
          ? original
          : (row['startDate'] ?? '') != ''
              ? 'From ${row['startDate']}'
              : '';
  final duration =
      (row['duration'] ?? '').toString().replaceFirst(RegExp(r'\.0$'), '');
  final unit = (row['durationUnit'] ?? '').toString();
  return [
    if (range.isNotEmpty) range,
    if (duration.isNotEmpty)
      '$duration ${duration == '1' ? unit.replaceFirst(RegExp(r's$'), '') : unit}'
          .trim(),
    if (row['semester'] != null) 'Semester ${row['semester']}'
  ].join(' · ');
}

void applyResumeHistory(
    ResumeData draft, RecordMap sections, List<RecordMap> records,
    {bool applyContact = true}) {
  String value(String k) => (sections[k] ?? '').toString().trim();
  List<String> lines(String key) =>
      value(key).split('\n').where((s) => s.trim().isNotEmpty).toList();
  if (applyContact) {
    if (value('email').isNotEmpty) draft.email = value('email');
    draft.summary = value('summary');
    draft.careerObjective = value('objective');
  }
  draft.additionalSections = {
    if (value('languages').isNotEmpty) 'LANGUAGES': value('languages'),
    if (value('links').isNotEmpty) 'LINKS': value('links'),
    if (value('other').isNotEmpty) 'ADDITIONAL INFORMATION': value('other'),
  };
  if (value('education').isNotEmpty) {
    draft.educationList = [
      for (final line in lines('education'))
        EducationEntry(
            degreeTitle: '', institution: line, yearRange: '', scoreMetric: '')
    ];
  }
  draft.achievementsList = lines('achievements');
  draft.softSkillsList = lines('softSkills');
  final skills = unique([
    ...draft.skillsMatrix.expand((group) => group.skills),
    for (final r in records) ...words(r['skillsEarned'])
  ]);
  draft.skillsMatrix = [
    if (skills.isNotEmpty) CategorizedSkill(category: 'Skills', skills: skills)
  ];
  draft.experiences = [];
  draft.projects = [];
  draft.hackathonsList = [];
  final groups = <String, List<String>>{};
  for (final r in records) {
    final title = (r['title'] ?? '').toString().trim();
    final org = (r['organization'] ?? '').toString().trim();
    final dates = experienceDates(r);
    final tools = words(r['skillsEarned']).join(', ');
    final body = unique([
      ...(r['outcome'] ?? '').toString().split('\n'),
      (r['workUrl'] ?? '').toString()
    ]).where((s) => s != title && s != dates && s != org).toList();
    switch (r['type']) {
      case 'PROJECT':
        draft.projects.add(ResumeProject(
            title: title,
            subtitle: [org, dates].where((s) => s.isNotEmpty).join(' · '),
            techStack: tools,
            bullets: body));
        break;
      case 'INTERNSHIP':
      case 'EXPERIENCE':
        draft.experiences.add(ExperienceEntry(
            role: title,
            duration: dates,
            bullets: [
              if (org.isNotEmpty) org,
              ...body,
              if (tools.isNotEmpty) 'Skills · $tools'
            ]));
        break;
      case 'HACKATHON':
        draft.hackathonsList.add([title, org, dates, ...body]
            .where((s) => s.isNotEmpty)
            .join(' · '));
        break;
      default:
        final issuer = org.isEmpty ? 'Learning and training' : org;
        groups.putIfAbsent(issuer, () => []).add(
            [title, dates, ...body].where((s) => s.isNotEmpty).join(' · '));
    }
  }
  draft.groupedCertifications = [
    for (final g in groups.entries)
      GroupedCertification(issuer: g.key, certifications: g.value)
  ];
}
