import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'opportunity_match.dart';

const practiceMinutes = [10, 20, 30, 45, 60, 90, 120];
const practiceKinds = ['Studied', 'Practised', 'Built something', 'Revised'];
String practiceKey(String skill) =>
    base64Url.encode(utf8.encode(canonical(skill))).replaceAll('=', '');
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime shiftDay(DateTime d, int offset) =>
    DateTime(d.year, d.month, d.day + offset);
typedef DayLog = Map<String, RecordMap>;

/// One editable total per skill per calendar day. No activity or rating is
/// created by a practice log. Profile additions are explicit and atomic.
class PracticeService {
  static const localKey = 'career_twin_pilot_v1';
  final String? uid;
  PracticeService(this.uid);
  CollectionReference<RecordMap> get days => FirebaseFirestore.instance
      .collection('students')
      .doc(uid!)
      .collection('practiceDays');
  Stream<DayLog> watch(DateTime now) => days
      .orderBy(FieldPath.documentId)
      .startAt([dayStamp(shiftDay(now, -27))])
      .endAt([dayStamp(now)])
      .snapshots()
      .map((snapshot) => {
            for (final doc in snapshot.docs)
              doc.id: RecordMap.from(doc.data()['entries'] as Map? ?? {})
          });

  Future<void> record(
      String day, String skill, RecordMap? entry, bool addToProfile) async {
    final db = FirebaseFirestore.instance;
    final batch = db.batch();
    final doc = days.doc(day);
    if (entry == null) {
      batch.update(doc, {
        'entries.${practiceKey(skill)}': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp()
      });
    } else {
      batch.set(
          doc,
          {
            'entries': {practiceKey(skill): entry},
            'updatedAt': FieldValue.serverTimestamp()
          },
          SetOptions(merge: true));
      if (addToProfile) {
        for (final path in ['users', 'students']) {
          batch.set(
              db.collection(path).doc(uid!),
              {
                'skills': FieldValue.arrayUnion([skill]),
                'updatedAt': FieldValue.serverTimestamp()
              },
              SetOptions(merge: true));
        }
      }
    }
    await batch.commit().timeout(const Duration(seconds: 12));
  }

  static Future<RecordMap> localData() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(localKey);
    return raw == null ? <String, dynamic>{} : jsonDecode(raw) as RecordMap;
  }

  static Future<void> storeLocal(RecordMap data) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(localKey, jsonEncode(data)))
      throw StateError('Storage unavailable');
  }
}

class PracticeSummary {
  final List<int> minutes = List.filled(28, 0);
  final Map<String, int> recent = {};
  final Map<String, int> previousBySkill = {};
  final List<RecordMap> records = [];
  final DateTime today;
  PracticeSummary(DayLog history, this.today) {
    for (var i = 0; i < 28; i++) {
      final date = dayStamp(shiftDay(today, -i));
      for (final e in (history[date] ?? {}).values.whereType<Map>()) {
        final skill = e['skill'], time = e['minutes'], kind = e['kind'];
        if (skill is! String ||
            skill.trim().isEmpty ||
            time is! int ||
            !practiceMinutes.contains(time) ||
            !practiceKinds.contains(kind)) continue;
        records
            .add({'day': date, 'skill': skill, 'minutes': time, 'kind': kind});
        minutes[i] += time;
        if (i < 14) {
          final week = i < 7 ? recent : previousBySkill;
          week.update(canonical(skill), (v) => v + time, ifAbsent: () => time);
        }
      }
    }
  }
  int get activeDays => minutes.take(7).where((m) => m > 0).length;
  int get total => minutes.take(7).fold(0, (s, m) => s + m);
  int get previous => minutes.skip(7).take(7).fold(0, (s, m) => s + m);
  // Rate per elapsed calendar day since first observed activity in the window.
  // Only reports behaviour, never a probability of hiring or passing a skill.
  int? get nextWeek {
    if (activeDays < 3) return null;
    final span = minutes.take(7).toList().lastIndexWhere((m) => m > 0) + 1;
    return (7 * total / span).round();
  }

  List<String> priorities(OpportunityMatch match, RoleCatalog catalog) {
    final steps = catalog.path(match);
    final required = match.requirements;
    final needingProof = required.where((s) => !match.linked.contains(s));
    final ready = steps.where((s) =>
        (catalog.before[canonical(s)] ?? const <String>[])
            .every((p) => match.known.contains(canonical(p))));
    final untried = ready.where((s) => !recent.containsKey(canonical(s)));
    return unique(
        [...untried, ...ready, ...steps, ...needingProof, ...required]);
  }
}
