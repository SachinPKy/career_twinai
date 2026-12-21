import 'package:digital_twin_advisor/models/student_profile.dart';
import 'package:digital_twin_advisor/services/opportunity_match.dart';
import 'package:digital_twin_advisor/services/practice_service.dart';
import 'package:digital_twin_advisor/services/resume_builder_service.dart';
import 'package:digital_twin_advisor/views/auth/login_screen.dart';
import 'package:digital_twin_advisor/views/planner/posting_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'The bundled catalogue separates JavaScript from Java and recognises C++',
      () async {
    final catalog = await RoleCatalog.load();
    expect(catalog.roles, isNotEmpty);
    final detected =
        catalog.suggest('JavaScript, C++, SQL, sql, Python and REST API');
    expect(detected, containsAll(['JavaScript', 'C++', 'SQL', 'Python']));
    expect(detected, isNot(contains('Java')));
    expect(detected.where((s) => s == 'SQL'), hasLength(1));
  });

  test('Skill progress keeps the two seven-day windows separate', () {
    final now = DateTime(2026, 1, 2);
    final history = <String, RecordMap>{
      for (final ago in [0, 6, 7, 13, 14])
        dayStamp(shiftDay(now, -ago)): {
          'python': {
            'skill': 'Python',
            'minutes': ago < 7 ? 30 : 10,
            'kind': 'Studied'
          },
          if (ago == 7)
            'java': {'skill': 'Java', 'minutes': 45, 'kind': 'Practised'}
        },
    };
    final summary = PracticeSummary(history, now);
    expect(summary.recent, {'python': 60});
    expect(summary.previousBySkill, {'python': 20, 'java': 45});
    expect(summary.previous, 65);
  });

  test(
      'Changing goals updates missing skills without adding them to the résumé',
      () {
    final profile = StudentProfile.fromMap({
      'displayName': 'Test Student',
      'skills': ['Python', 'SQL'],
      'department': 'Computer Science',
      'collegeName': 'Test College',
      'batch': '2023-2027',
      'careerPath': 'Data Analyst'
    }, 'test');
    expect(profile.isProfileComplete, isTrue);
    final data = OpportunityMatch(profile.toMap(), {
      'requiredSkills': ['Python', 'SQL', 'PowerBI']
    });
    final backend = OpportunityMatch(profile.toMap(), {
      'requiredSkills': ['Python', 'Java', 'Git']
    });
    expect(data.missing, ['PowerBI']);
    expect(backend.missing, ['Java', 'Git']);
    final draft = ResumeBuilderService().fromRecords(profile);
    expect(draft.containsSampleData, isFalse);
    expect(draft.skillsMatrix.single.skills, ['Python', 'SQL']);
  });

  testWidgets('A phone-sized login offers one account with Google or email',
      (tester) async {
    tester.view.physicalSize = const Size(340, 750);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    for (final label in [
      'Continue with Google',
      'Sign in',
      'Sign up',
      'Email',
      'Password'
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    for (final label in [
      'Student',
      'Faculty',
      'Recruiter',
      'Roll number',
      'Demo'
    ]) {
      expect(find.text(label), findsNothing);
    }
    await tester.ensureVisible(find.text('Sign up'));
    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Tailoring accepts a job and company without requiring eligibility fields',
      (tester) async {
    RecordMap? result;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (ctx) => Scaffold(
                  body: TextButton(
                    onPressed: () async {
                      result = await Navigator.push<RecordMap>(
                          ctx,
                          MaterialPageRoute(
                              builder: (_) => PostingForm(
                                  catalog: RoleCatalog([], []),
                                  tailoring: true)));
                    },
                    child: const Text('Tailor'),
                  ),
                ))));
    await tester.tap(find.text('Tailor'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Python and SQL');
    await tester.tap(find.text('Suggest skills'));
    await tester.pump();
    await tester.enterText(fields.at(2), 'Data Analyst');
    await tester.enterText(fields.at(3), 'Example Ltd');
    final submit = find.text('Update draft for this job');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(result?['company'], 'Example Ltd');
    expect(result?['role'], 'Data Analyst');
    expect(result?['requiredSkills'], unorderedEquals(['Python', 'SQL']));
  });
}
