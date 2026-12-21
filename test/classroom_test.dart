import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:digital_twin_advisor/views/classes/classes_screen.dart';
import 'package:digital_twin_advisor/theme/app_theme.dart';

class _Auth extends FirebaseAuthPlatform {
  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;
  @override
  FirebaseAuthPlatform setInitialValues(
          {PigeonUserDetails? currentUser, String? languageCode}) =>
      this;
  @override
  UserPlatform get currentUser => _User(this);
}

class _Factors extends MultiFactorPlatform {
  _Factors(super.auth);
}

class _User extends UserPlatform {
  _User(FirebaseAuthPlatform auth)
      : super(
            auth,
            _Factors(auth),
            PigeonUserDetails(
                userInfo: PigeonUserInfo(
                    uid: 'mentor',
                    email: 'mentor@example.org',
                    isAnonymous: false,
                    isEmailVerified: true),
                providerData: []));
  @override
  Future<String?> getIdToken(bool forceRefresh) async => 'test-only';
}

// An indeterminate progress bar remains active under the modal until it closes.
Future<void> showDialogFrame(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();
  setUpAll(() async {
    await Firebase.initializeApp();
    FirebaseAuthPlatform.instance = _Auth();
  });
  testWidgets(
      'Mentor2 opens a combined roster on a narrow phone and sends a targeted message',
      (tester) async {
    tester.view.physicalSize = const Size(340, 810);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const room = {
      'code': 'BCDE234567',
      'name': 'Cloud',
      'role': 'Mentor2',
      'mentor1': 'One',
      'mentor2': 'Two',
      'count': 1
    };
    const student = {
      'id': 'user1',
      'name': 'Test Member',
      'email': 'member@example.org',
      'classes': [room],
      'career_readiness': 58,
      'status': 'Developing',
      'skills': ['Python'],
      'skill_levels': {'Python': 60},
      'activities': []
    };
    final calls = <String>[];
    await http.runWithClient(() async {
      await tester.pumpWidget(
          MaterialApp(theme: AppTheme.warmTheme, home: const ClassesScreen()));
      await tester.pumpAndSettle();
      expect(find.text('All students'), findsOneWidget);
      expect(find.text('Remove Mentor2'), findsNothing);
      expect(find.text('Add Mentor2'), findsNothing);
      await tester.tap(find.text('All students'));
      await tester.pumpAndSettle();
      expect(find.text('Test Member'), findsOneWidget);
      await tester.tap(find.text('Test Member'));
      await tester.pumpAndSettle();
      expect(find.text('Download CSV'), findsOneWidget);
      expect(find.text('Remove from class'), findsNothing);
      await tester.tap(find.text('Message'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byType(TextField).last, 'Please review the SQL workshop.');
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(calls.last, 'POST /api/classes/BCDE234567/messages/user1');
      expect(find.text('Message sent.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
        () => MockClient((req) async {
              calls.add('${req.method} ${req.url.path}');
              expect(req.headers['Authorization'], 'Bearer test-only');
              final result = switch (req.url.path) {
                '/api/classes' => [room],
                '/api/classes/people' => [student],
                '/api/classes/BCDE234567/members/user1' => student,
                '/api/classes/BCDE234567/messages/user1' => {'sent': true},
                _ => throw StateError('Unexpected call to ${req.url}')
              };
              return http.Response(jsonEncode(result), 200);
            }));
  });
  testWidgets('Join previews the mentors and requires consent before sharing',
      (tester) async {
    const c = {
      'code': 'BCDE234567',
      'name': 'Robotics',
      'mentor1': 'Anita',
      'mentor2': 'Ravi',
      'count': 0
    };
    bool joined = false;
    await http.runWithClient(() async {
      await tester.pumpWidget(
          MaterialApp(theme: AppTheme.warmTheme, home: const ClassesScreen()));
      await tester.pumpAndSettle();
      Future<void> preview() async {
        await tester.tap(find.text('Join class'));
        await showDialogFrame(tester);
        await tester.enterText(find.byType(TextField), c['code'] as String);
        await tester.tap(find.text('Preview'));
        await showDialogFrame(tester);
        expect(joined, isFalse);
        expect(find.textContaining('Mentor2 · Ravi'), findsOneWidget);
      }

      await preview();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await preview();
      await tester.tap(find.text('Join and share'));
      await tester.pumpAndSettle();
      expect(joined, isTrue);
      expect(find.text('Leave class'), findsOneWidget);
      expect(find.text('All students'), findsNothing);
      expect(find.text('Add Mentor2'), findsNothing);
      expect(tester.takeException(), isNull);
    },
        () => MockClient((req) async {
              final member = {...c, 'role': 'Student', 'count': 1};
              if (req.url.path == '/api/classes')
                return http.Response(jsonEncode([if (joined) member]), 200);
              expect(req.url.path, '/api/classes/join');
              final body = jsonDecode(req.body);
              expect(body['code'], c['code']);
              joined = body['confirm'];
              return http.Response(jsonEncode(joined ? member : c), 200);
            }));
  });
  testWidgets('Creator adds Mentor2 only after reviewing the email',
      (tester) async {
    String second = '';
    await http.runWithClient(() async {
      await tester.pumpWidget(
          MaterialApp(theme: AppTheme.warmTheme, home: const ClassesScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Mentor2'));
      await showDialogFrame(tester);
      await tester.enterText(find.byType(TextField), 'second@example.org');
      await tester.tap(find.text('Continue'));
      await showDialogFrame(tester);
      expect(second, isEmpty);
      expect(find.textContaining('second@example.org'), findsOneWidget);
      await tester.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Add Mentor2')));
      await tester.pumpAndSettle();
      expect(second, 'Ravi');
      expect(find.text('Remove Mentor2'), findsOneWidget);
      expect(find.text('Leave class'), findsNothing);
      expect(tester.takeException(), isNull);
    },
        () => MockClient((req) async {
              if (req.method == 'POST') {
                expect(req.url.path, '/api/classes/BCDE234567/mentor2');
                expect(jsonDecode(req.body), {'email': 'second@example.org'});
                second = 'Ravi';
                return http.Response('{}', 200);
              }
              return http.Response(
                  jsonEncode([
                    {
                      'code': 'BCDE234567',
                      'name': 'Robotics',
                      'mentor1': 'Anita',
                      'mentor2': second,
                      'count': 12,
                      'role': 'Mentor1'
                    }
                  ]),
                  200);
            }));
  });
}
