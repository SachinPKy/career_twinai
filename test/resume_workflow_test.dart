import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:digital_twin_advisor/models/job_role.dart';
import 'package:digital_twin_advisor/models/student_profile.dart';
import 'package:digital_twin_advisor/services/opportunity_match.dart';
import 'package:digital_twin_advisor/services/pdf_service.dart';
import 'package:digital_twin_advisor/services/practice_service.dart';
import 'package:digital_twin_advisor/services/resume_builder_service.dart';
import 'package:digital_twin_advisor/services/resume_history.dart';
import 'package:digital_twin_advisor/views/dashboard/skill_progress.dart';
import 'package:digital_twin_advisor/views/profile/resume_review.dart';
import 'package:digital_twin_advisor/theme/app_theme.dart';

const rows = <RecordMap>[
  {
    'type': 'PROJECT',
    'title': 'Library Search',
    'skillsEarned': ['SQL', 'C++'],
    'outcome': 'Created an index.',
    'workUrl': 'https://example.org/work'
  },
  {
    'type': 'INTERNSHIP',
    'title': 'Data Intern',
    'organization': 'Example Labs',
    'dateLabel': 'May 2025 – July 2025',
    'skillsEarned': ['Python']
  },
  {
    'type': 'CERTIFICATION',
    'title': 'Advanced C#',
    'organization': 'Test Academy',
    'completionDate': '2025-03-07'
  },
  {'type': 'HACKATHON', 'title': 'AI Sprint'},
];
const details = <String, String>{
  'summary': 'Engineering student building practical software.',
  'education': 'B.Tech Computer Science, 2023–27\nExample College',
  'email': 'contact@example.org',
  'languages': 'English and Malayalam',
  'achievements': 'First prize at the technical expo.',
  'links': 'https://example.org/portfolio',
};
final profile = StudentProfile.fromMap({
  'email': 'login@example.org',
  'name': 'Test Student',
  'skills': ['SQL', 'Python', 'JS'],
  'careerPath': 'Data Analyst'
}, 'a');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'Reviewed entries merge without losing a corrected name or duplicating records',
      () {
    final merged = mergeEntries([
      {'id': 'abc', ...rows.first, 'outcome': 'Edited outcome'}
    ], rows);
    expect(merged, hasLength(4));
    expect(merged.first['outcome'], 'Edited outcome');
    expect(merged.first['id'], 'abc');
  });

  test(
      'Both PDF formats are generated from the saved contact and activity history',
      () async {
    final draft = ResumeBuilderService().fromRecords(profile);
    applyResumeHistory(draft, details, rows);
    expect(draft.email, 'contact@example.org');
    expect(profile.email, 'login@example.org');
    expect(draft.educationList, hasLength(2));
    expect(draft.projects.single.techStack, 'SQL, C++');
    expect(draft.projects.single.bullets, contains('https://example.org/work'));
    expect(draft.experiences.single.duration, 'May 2025 – July 2025');
    expect(draft.additionalSections['LANGUAGES'], 'English and Malayalam');
    expect(draft.groupedCertifications.single.certifications.single,
        contains('Advanced C#'));
    expect(draft.hackathonsList.single, 'AI Sprint');
    expect(draft.containsSampleData, isFalse);
    for (final build in [
      PdfService.generateStandardResumePdf,
      PdfService.generateTargetedCvPdf
    ]) {
      final bytes = await build(draft);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(2000));
    }
  });

  testWidgets(
      'Phone review keeps edited details, lets the user exclude entries and returns no raw upload',
      (tester) async {
    tester.view.physicalSize = const Size(340, 750);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    RecordMap? result;
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.warmTheme,
        home: Builder(
            builder: (ctx) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      result = await Navigator.push<RecordMap>(
                          ctx,
                          MaterialPageRoute(
                              builder: (_) => const ResumeReview(current: {
                                    'name': 'Existing Name'
                                  }, skills: [
                                    'Git'
                                  ], saved: {
                                    'revision': 2
                                  }, scan: {
                                    'name': 'New Name',
                                    'phone': '+91 98765 43210',
                                    'text': 'original text',
                                    'email': 'contact@example.org',
                                    'skills': ['Python', 'SQL', 'C++'],
                                    'declaredSkills': ['Python', 'SQL'],
                                    'entries': rows,
                                    'sections': details
                                  })));
                    },
                    child: const Text('Review'))))));
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('Existing Name'), findsOneWidget);
    expect(find.text('+91 98765 43210'), findsOneWidget);
    await tester.ensureVisible(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue to profile'));
    await tester.pumpAndSettle();
    expect(result?['fields']['name'], 'Existing Name');
    expect(result?['skills'], containsAll(['Git', 'SQL', 'Python']));
    expect(result?['skills'], isNot(contains('C++')));
    expect(result?['resume']['entries'], hasLength(3));
    expect(result?['resume']['revision'], 2);
    expect(result.toString(), isNot(contains('original text')));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Career comparison searches roles by skill and displays role-specific coverage',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(340, 580));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final catalog = await RoleCatalog.load();
    final roles =
        catalog.roles.map((r) => JobRole.fromMap(r, r['id'])).toList();
    JobRole? role;
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.warmTheme,
        home: Builder(
            builder: (ctx) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      role = await showModalBottomSheet<JobRole>(
                          context: ctx,
                          isScrollControlled: true,
                          builder: (_) =>
                              CareerPicker(profile: profile, roles: roles));
                    },
                    child: const Text('Switch'))))));
    await tester.tap(find.text('Switch'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.enterText(find.byType(TextField), 'Data Analyst');
    await tester.pumpAndSettle();
    expect(find.text('2 of 6 skills listed'), findsOneWidget);
    expect(find.text('33%'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Frontend Developer');
    await tester.pumpAndSettle();
    expect(find.text('1 of 6 skills listed'), findsOneWidget);
    await tester.ensureVisible(find.text('1 of 6 skills listed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 of 6 skills listed'));
    await tester.pumpAndSettle();
    expect(role?.title, 'Frontend Developer');
    expect(profile.skillNames, contains('Python'));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Progress shows only practice for that skill, the previous week and linked work',
      (tester) async {
    final now = DateTime(2026, 1, 20);
    final history = PracticeSummary({
      dayStamp(now): {
        'a': {'minutes': 30, 'skill': 'JS', 'kind': 'Studied'},
        'b': {'minutes': 60, 'skill': 'SQL', 'kind': 'Studied'}
      },
      dayStamp(shiftDay(now, -7)): {
        'a': {'minutes': 10, 'skill': 'JavaScript', 'kind': 'Studied'}
      }
    }, now);
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SkillLine(
                name: 'JavaScript',
                listed: true,
                rating: 3,
                history: history,
                work: const ['Budget app'],
                checkIn: () => tapped = true,
                learn: () {}))));
    expect(find.textContaining('30 min this week'), findsOneWidget);
    await tester.tap(find.text('JavaScript'));
    await tester.pumpAndSettle();
    expect(find.textContaining('+20 min'), findsOneWidget);
    expect(find.textContaining('Budget app'), findsOneWidget);
    await tester.tap(find.text('Log practice'));
    expect(tapped, isTrue);
  });

  testWidgets('Self-rating sheet returns only a deliberately chosen level',
      (tester) async {
    int? rating;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (ctx) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      rating = await showModalBottomSheet<int>(
                          context: ctx,
                          isScrollControlled: true,
                          builder: (_) => const SkillRatingSheet(
                              skill: 'Python', score: 2));
                    },
                    child: const Text('Rate'))))));
    await tester.tap(find.text('Rate'));
    await tester.pumpAndSettle();
    expect(find.text('Rate your Python skills'), findsOneWidget);
    await tester.tap(find.text('I work independently'));
    await tester.pumpAndSettle();
    expect(rating, 3);
    expect(tester.takeException(), isNull);
  });
}
