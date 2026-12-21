import 'package:cloud_firestore/cloud_firestore.dart';

/// Persistent student-owned activity history and certificate screening reports.
class StudentActivityService {
  final FirebaseFirestore _firestore;

  StudentActivityService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  Stream<List<Map<String, dynamic>>> watchActivities(String studentId) {
    return _firestore
        .collection('students')
        .doc(studentId)
        .collection('activities')
        .snapshots()
        .map((snapshot) {
      final records = snapshot.docs
          .map((doc) => <String, dynamic>{
                'id': doc.id,
                ...doc.data(),
              })
          .toList();
      records.sort((a, b) => (b['completionDate'] ?? '')
          .toString()
          .compareTo((a['completionDate'] ?? '').toString()));
      return records;
    });
  }

  Future<List<Map<String, dynamic>>> getActivities(String studentId) async {
    final snapshot = await _firestore
        .collection('students')
        .doc(studentId)
        .collection('activities')
        .get();
    final records = snapshot.docs
        .map((doc) => <String, dynamic>{
              'id': doc.id,
              ...doc.data(),
            })
        .toList();
    records.sort((a, b) => (b['completionDate'] ?? '')
        .toString()
        .compareTo((a['completionDate'] ?? '').toString()));
    return records;
  }

  Future<void> saveActivity({
    required String studentId,
    required Map<String, dynamic> activity,
  }) async {
    final studentRef = _firestore.collection('students').doc(studentId);
    final activityRef =
        studentRef.collection('activities').doc(activity['id'].toString());
    final earnedSkills = (activity['skillsEarned'] as List<dynamic>? ?? [])
        .map((skill) => skill.toString().trim())
        .where((skill) => skill.isNotEmpty)
        .toSet();
    final update = <String, dynamic>{
      if (earnedSkills.isNotEmpty)
        'skills': FieldValue.arrayUnion(earnedSkills.toList()),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    final batch = _firestore.batch();
    batch.set(activityRef, activity);
    batch.set(studentRef, update, SetOptions(merge: true));
    batch.set(_firestore.collection('users').doc(studentId), update,
        SetOptions(merge: true));
    await batch.commit();
  }
}
