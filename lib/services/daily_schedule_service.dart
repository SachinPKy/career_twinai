import 'package:cloud_firestore/cloud_firestore.dart';
import 'opportunity_match.dart';

/// Each local calendar day has a private checklist separate from skill evidence.
class DailyScheduleService {
  final DocumentReference<RecordMap> ref;
  DailyScheduleService(String uid, String day)
      : ref = FirebaseFirestore.instance
            .collection('students')
            .doc(uid)
            .collection('dayPlans')
            .doc(day);

  Stream<DocumentSnapshot<RecordMap>> watch() =>
      ref.snapshots(includeMetadataChanges: true);

  Future<void> add(String title) => ref.set({
        'tasks': FieldValue.arrayUnion([title.trim()])
      }, SetOptions(merge: true));

  Future<void> check(String task, bool value) => ref.set({
        'completed': value
            ? FieldValue.arrayUnion([task])
            : FieldValue.arrayRemove([task])
      }, SetOptions(merge: true));

  Future<void> remove(String task) => ref.set({
        'tasks': FieldValue.arrayRemove([task]),
        'completed': FieldValue.arrayRemove([task])
      }, SetOptions(merge: true));
}
