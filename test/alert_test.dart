import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:digital_twin_advisor/views/alerts/notification_center.dart';
import 'package:digital_twin_advisor/theme/app_theme.dart';

void main() {
  test(
      'The notification dot excludes baselines, seen entries and future reminders',
      () {
    expect(isNewAlert({'firstSeen': 0}, 100, 200), isFalse);
    expect(isNewAlert({'firstSeen': 100}, 100, 200), isFalse);
    expect(isNewAlert({'firstSeen': 201}, 100, 200), isFalse);
    expect(isNewAlert({'firstSeen': 150}, 100, 200), isTrue);
  });
  testWidgets(
      'Narrow opportunity list searches and filters by class or internship and sets reminders',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(330, 690));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String? picked;
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.warmTheme,
        home: Scaffold(
            body: ListView(children: [
          AlertList(
              uid: 'user',
              previous: 0,
              onRemind: (r) => picked = r['title'],
              rows: const [
                {
                  'kind': 'Internship',
                  'topic': 'external',
                  'title': 'Data Intern',
                  'provider': 'Example Labs',
                  'source': 'Example Labs',
                  'place': 'Bengaluru',
                  'url': 'https://example.org/apply',
                  'firstSeen': 1,
                  'date': ''
                },
                {
                  'kind': 'Workshop',
                  'topic': 'classes',
                  'title': 'Python lab',
                  'source': 'My club',
                  'provider': 'Example school',
                  'url': '',
                  'date': '2099-01-01',
                  'dateLabel': 'Starts',
                  'place': 'Kochi',
                  'firstSeen': 1
                },
                {
                  'kind': 'Reminder',
                  'topic': 'reminders',
                  'title': 'Read notes',
                  'provider': 'Course',
                  'firstSeen': 10,
                  'url': 'https://example.org/'
                }
              ])
        ]))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('My classes'));
    await tester.pumpAndSettle();
    expect(find.text('Python lab'), findsOneWidget);
    expect(find.text('Data Intern'), findsNothing);
    await tester.tap(find.text('Internship'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'bengaluru');
    await tester.pumpAndSettle();
    expect(find.text('Data Intern'), findsOneWidget);
    await tester.ensureVisible(find.text('Remind me'));
    await tester.tap(find.text('Remind me'));
    expect(picked, 'Data Intern');
    expect(tester.takeException(), isNull);
  });
}
