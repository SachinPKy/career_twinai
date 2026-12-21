import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';

typedef RecordMap = Map<String, dynamic>;

String keyOf(String text) =>
    text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

const _aliases = {
  'js': 'javascript',
  'nodejs': 'node.js',
  'node js': 'node.js',
  'react.js': 'react',
  'reactjs': 'react',
  'rest api': 'rest apis',
  'restful apis': 'rest apis',
  'scikit learn': 'scikit-learn',
  'sklearn': 'scikit-learn',
  'powerbi': 'power bi',
  'amazon web services': 'aws',
  'ml': 'machine learning',
  'postgres': 'postgresql',
  'k8s': 'kubernetes',
  'html5': 'html',
  'css3': 'css',
  'dsa': 'data structures and algorithms',
  'cse': 'computer science and engineering',
  'computer science & engineering': 'computer science and engineering',
  'it': 'information technology',
  'ece': 'electronics and communication engineering',
  'eee': 'electrical and electronics engineering',
};

String canonical(String s) => _aliases[keyOf(s)] ?? keyOf(s);
String departmentKey(String value) => canonical(keyOf(value)
    .replaceFirst(RegExp(r'^b\.?\s*(?:tech|e)\.?\s+(?:in\s+)?'), ''));
List<String> words(dynamic items) => items is List
    ? items
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList()
    : [];
List<String> unique(Iterable<String> items) {
  final seen = <String>{};
  return items
      .where((s) => s.trim().isNotEmpty && seen.add(canonical(s)))
      .toList();
}

Uri? postingLink(dynamic value) {
  final uri = Uri.tryParse(value?.toString().trim() ?? '');
  return uri != null &&
          uri.scheme == 'https' &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty
      ? uri
      : null;
}

String dayStamp(DateTime date) => date.toIso8601String().split('T').first;
DateTime? closingDate(dynamic value) {
  final d = value is Timestamp
      ? value.toDate()
      : DateTime.tryParse(value?.toString() ?? '');
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// One comparison for both the applicant and the recruiter. Matching a term
/// indicates a recorded skill. Evidence and formal criteria remain separate.
class OpportunityMatch {
  final RecordMap student;
  final RecordMap drive;
  final List<String> requirements;
  final Map<String, List<RecordMap>> evidence = {};
  final Set<String> known = {};
  final List<String> blockers = [];
  final List<String> unknown = [];
  final List<String> passed = [];

  static bool activeDrive(RecordMap d) {
    final raw = d['deadline'];
    final date = closingDate(raw);
    return d['active'] == true &&
        postingLink(d['sourceUrl']) != null &&
        (raw == null ||
            (date != null &&
                !date
                    .isBefore(closingDate(DateTime.now().toIso8601String())!)));
  }

  OpportunityMatch(this.student, this.drive)
      : requirements = unique(words(drive['requiredSkills'])) {
    for (final a in (student['activities'] as List? ?? []).whereType<Map>()) {
      final record = RecordMap.from(a);
      final date = closingDate(a['completionDate'] ?? a['date']);
      if (date == null || date.isAfter(DateTime.now())) continue;
      for (final skill in unique(words(a['skillsEarned']))) {
        evidence.putIfAbsent(canonical(skill), () => []).add(record);
      }
    }
    known.addAll(words(student['skills']).map(canonical));
    final levels = student['skill_levels'];
    if (levels is Map) {
      for (final entry in levels.entries) {
        if ((num.tryParse(entry.value.toString()) ?? 0) > 0)
          known.add(canonical(entry.key.toString()));
      }
    }
    known.addAll(evidence.keys);
    void threshold(String label, dynamic value, dynamic threshold, int max) {
      if (threshold == null) return;
      final min = num.tryParse(threshold.toString());
      if (min == null || !min.isFinite || min < 0 || min > max) {
        unknown.add('Confirm the $label requirement');
        return;
      }
      if (min == 0) return;
      final n = num.tryParse(value.toString());
      if (n == null ||
          !n.isFinite ||
          n <= 0 ||
          n > max ||
          (label == 'Semester' && n % 1 != 0)) {
        unknown.add(
            'Add your ${label == "Semester" ? "semester" : label} to check the minimum of $min');
      } else if (n < min) {
        blockers.add('$label $n is below the minimum of $min');
      } else {
        passed.add('$label $n meets the minimum of $min');
      }
    }

    threshold('CGPA', student['cgpa'], drive['minCgpa'], 10);
    threshold('Semester', student['current_semester'], drive['minSemester'], 8);
    final departments = words(drive['eligibleDepartments']);
    if (departments.isNotEmpty) {
      final dept =
          (student['department'] ?? student['degree'] ?? '').toString().trim();
      if (dept.isEmpty) {
        unknown.add('Add your department');
      } else if (departments.map(departmentKey).contains(departmentKey(dept))) {
        passed.add('$dept is listed');
      } else {
        blockers.add('Check your department against ${departments.join(", ")}');
      }
    }
    final deadline = closingDate(drive['deadline']);
    if (deadline != null &&
        dayStamp(deadline).compareTo(dayStamp(DateTime.now())) < 0) {
      blockers.add('Closed on ${dayStamp(deadline)}');
    }
  }
  List<String> get missing =>
      requirements.where((s) => !known.contains(canonical(s))).toList();
  List<String> get linked =>
      requirements.where((s) => evidence.containsKey(canonical(s))).toList();
  int get covered => requirements.length - missing.length;
  bool get matches =>
      missing.isEmpty &&
      unknown.isEmpty &&
      blockers.isEmpty &&
      (requirements.isNotEmpty || passed.isNotEmpty);
  String get verdict => blockers.isNotEmpty
      ? 'Criteria to review'
      : unknown.isNotEmpty
          ? 'Details needed'
          : missing.isNotEmpty
              ? 'Skills to build'
              : matches
                  ? 'Listed criteria met'
                  : 'No criteria supplied';
}

/// Uses the same version of the role catalogue and prerequisites as the API.
/// Extraction is a local suggestion. Users always confirm the final requirements.
class RoleCatalog {
  final List<RecordMap> roles;
  final Map<String, List<String>> before = {};
  final Map<String, String> terms = {};
  RoleCatalog(this.roles, List<RecordMap> edges) {
    for (final role in roles) {
      for (final skill in [
        ...words(role['required_skills']),
        ...words(role['optional_skills'])
      ]) {
        terms[keyOf(skill)] = skill;
      }
    }
    for (final edge in edges) {
      before
          .putIfAbsent(canonical(edge['target']), () => [])
          .add(edge['prerequisite']);
    }
    for (final term in [
      'Excel',
      'SQL',
      'Python',
      'Java',
      'JavaScript',
      'C#',
      'C++',
      'Go',
      'Rust',
      'Django',
      'FastAPI',
      'Figma',
      'Power BI',
      'Communication',
      'Teamwork',
      'Problem solving',
      'Data structures and algorithms',
      'Spring Boot',
      'Tableau',
      'AutoCAD',
      'MATLAB',
      'SolidWorks',
      'CAD',
      'VLSI',
      'Embedded C',
      'Verilog',
      'IoT',
      'PCB design',
      'PLC',
      'Revit',
      'BIM',
      'Project management',
      'GitHub',
      'Pandas',
      'Flutter',
      'Dart',
      'Kotlin',
      'Swift',
      'Microsoft Office',
      'Linux',
      'Docker',
      'Machine Learning'
    ]) {
      terms[keyOf(term)] = term;
    }
    for (final alias in _aliases.entries) {
      final label = terms[alias.value];
      if (label != null) terms[alias.key] = label;
    }
  }

  static Future<RoleCatalog> load() async {
    Future<List<RecordMap>> read(String name) async =>
        (jsonDecode(await rootBundle.loadString(
                'backend/data/career_knowledge/$name.json')) as List)
            .cast<RecordMap>();
    return RoleCatalog(await read('careers'), await read('prerequisites'));
  }

  List<String> suggest(String text) {
    final found = <String>[];
    for (final e in terms.entries) {
      // Guard short programming names and avoid matching Java inside JavaScript.
      final term = const ['c', 'r', 'go'].contains(e.key) ? e.value : e.key;
      final pattern = RegExp(
          r'(^|[^a-zA-Z0-9+#])' + RegExp.escape(term) + r'(?=$|[^a-zA-Z0-9+#])',
          caseSensitive: const ['c', 'r', 'go'].contains(e.key));
      if (pattern.hasMatch(text)) found.add(e.value);
    }
    return unique(found);
  }

  List<String> path(OpportunityMatch match) {
    final seen = {...match.known};
    final steps = <String>[];
    void visit(String skill) {
      if (!seen.add(canonical(skill))) return;
      for (final dep in before[canonical(skill)] ?? const <String>[]) {
        visit(dep);
      }
      steps.add(skill);
    }

    for (final gap in match.missing) {
      visit(gap);
    }
    return steps;
  }
}

String practiceTask(String skill) {
  switch (canonical(skill)) {
    case 'python':
      return 'Clean an open dataset, handle missing rows and publish a reproducible script with before and after counts.';
    case 'sql':
      return 'Join two open datasets. Save the query, a result table and one check for double counting.';
    case 'power bi':
    case 'tableau':
    case 'excel':
      return 'Chart a local issue such as bus delays. Label your data source and explain one decision the chart supports.';
    case 'pandas':
    case 'statistics':
      return 'Summarise an open dataset. Identify outliers and document how they change the result.';
    case 'docker':
      return 'Package a small service with a Dockerfile and document how a classmate can run it.';
    case 'linux':
      return 'Write a script that summarises a sample log. Include the input, output and a README.';
    case 'git':
    case 'github':
      return 'Make a small open source contribution. Link the change and describe the feedback you received.';
    case 'rest apis':
    case 'fastapi':
      return 'Build an endpoint for a campus resource. Document a valid request and how an invalid one is handled.';
    case 'flutter':
    case 'react':
    case 'javascript':
    case 'html':
    case 'css':
      return 'Make a mobile friendly directory of campus services. Show how a student finds one service using a keyboard.';
    case 'communication':
      return 'Record a two-minute project walkthrough. Ask a classmate what they understood, then revise it.';
    default:
      return 'Use $skill in a small project for your class or community. Link the work and describe the problem, your contribution and one observable result.';
  }
}
