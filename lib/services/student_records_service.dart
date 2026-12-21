import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'save_file.dart';

/// Personal inbox and export of a freshly authorized class record.
class StudentRecordsService {
  final FirebaseFirestore _db;
  StudentRecordsService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  Stream<List<Map<String, dynamic>>> watchInbox(String studentId) async* {
    final user = _db.collection('users').doc(studentId);
    final legacy = (await user.get()).data()?['inbox'];
    final older = (legacy is List ? legacy : [])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList()
        .reversed;
    await for (final items in user
        .collection('messages')
        .orderBy('sentAt', descending: true)
        .snapshots()) {
      yield [
        for (final doc in items.docs)
          {
            ...doc.data(),
            'sentAt': (doc.data()['sentAt'] as Timestamp?)
                    ?.toDate()
                    .toLocal()
                    .toString()
                    .split('.')
                    .first ??
                ''
          },
        ...older,
      ];
    }
  }

  Future<void> exportStudentRecord(Map<String, dynamic> student) async {
    final activities = (student['activities'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((activity) => Map<String, dynamic>.from(activity))
        .toList();
    final rows = <List<String>>[
      ['Student record export'],
      [
        'Name',
        _value(student, ['name', 'displayName'])
      ],
      [
        'Student ID',
        _value(student, ['id', 'uid'])
      ],
      [
        'Email',
        _value(student, ['email'])
      ],
      [
        'Department',
        _value(student, ['department', 'degree'])
      ],
      [
        'College',
        _value(student, ['collegeName', 'college'])
      ],
      [
        'CGPA',
        _value(student, ['cgpa'])
      ],
      [
        'Target role',
        _value(student, ['target_role', 'targetRole'])
      ],
      for (final key in [
        'batch',
        'current_semester',
        'skills',
        'skill_levels',
        'skill_gap',
        'career_readiness',
        'githubUrl',
        'linkedinUrl'
      ])
        [
          key.replaceAll('_', ' '),
          _value(student, [key])
        ],
      [],
      [
        'Type',
        'Activity',
        'Organization',
        'Semester',
        'Duration',
        'Started',
        'Completed',
        'Skills',
        'Certificate screening (student reported)',
        'Outcome',
        'Work URL'
      ],
      ...activities.map((activity) => [
            _value(activity, ['type']),
            _value(activity, ['title']),
            _value(activity, ['organization']),
            _value(activity, ['semester']),
            '${_value(activity, ['duration'])} ${_value(activity, [
                  'durationUnit'
                ])}',
            _value(activity, ['startDate']),
            _value(activity, ['completionDate', 'dateLabel', 'date']),
            (activity['skillsEarned'] as List<dynamic>? ?? []).join('; '),
            _value(activity, ['certificateStatus']),
            _value(activity, ['outcome']),
            _value(activity, ['workUrl']),
          ]),
    ];
    final csv = rows.map((row) => row.map(_csv).join(',')).join('\r\n');
    final safeName = _value(student, ['name', 'id'])
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    await saveBytes(
      mime: 'text/csv;charset=utf-8',
      fileName: 'career_twin_$safeName.csv',
      bytes: Uint8List.fromList(utf8.encode(csv)),
    );
  }

  String _value(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    return '';
  }

  String _csv(String value) {
    if (RegExp(r'^\s*[=+@-]').hasMatch(value)) value = "'$value";
    return '"${value.replaceAll('"', '""')}"';
  }
}
