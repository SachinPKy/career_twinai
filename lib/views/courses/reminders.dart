import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/save_file.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/opportunity_match.dart';

CollectionReference<RecordMap> reminders(String uid) =>
    FirebaseFirestore.instance
        .collection('students')
        .doc(uid)
        .collection('reminders');

Future<void> scheduleCourse(BuildContext context, String uid, String title,
    String url, DateTime? event) async {
  final now = DateTime.now();
  final today = DateUtils.dateOnly(now);
  if (event != null && event.isBefore(today)) return;
  final date = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: today,
      lastDate: event ?? DateTime(now.year + 2),
      helpText: 'Remind me on');
  if (!context.mounted || date == null) return;
  final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))));
  if (!context.mounted || time == null) return;
  final due = DateTime(date.year, date.month, date.day, time.hour, time.minute);
  final messenger = ScaffoldMessenger.of(context);
  if (!due.isAfter(DateTime.now())) {
    messenger.showSnackBar(
        const SnackBar(content: Text('Pick a time in the future.')));
    return;
  }
  try {
    final ref = reminders(uid).doc();
    await ref.set({'title': title, 'url': url, 'due': Timestamp.fromDate(due)});
    messenger.showSnackBar(SnackBar(
        content: const Text(
            'Saved on Home. Enable study alerts from the bell or use your calendar.'),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
            label: 'Calendar',
            onPressed: () =>
                exportReminder(messenger, ref.id, title, due, url))));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(
        content: Text('Could not schedule the reminder. Please reconnect.')));
  }
}

Future<void> exportReminder(ScaffoldMessengerState messenger, String id,
    String title, DateTime due, String url) async {
  String stamp(DateTime at) =>
      at
          .toUtc()
          .toIso8601String()
          .split('.')
          .first
          .replaceAll(RegExp('[-:]'), '') +
      'Z';
  String escape(String value) => value
      .replaceAll('\\', '\\\\')
      .replaceAll(RegExp(r'[\r\n]+'), ' ')
      .replaceAll(',', '\\,')
      .replaceAll(';', '\\;');
  final calendar = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//CareerTwin//Study plan//EN',
    'BEGIN:VEVENT',
    'UID:$id@careertwin',
    'DTSTAMP:${stamp(DateTime.now())}',
    'DTSTART:${stamp(due)}',
    'DTEND:${stamp(due.add(const Duration(minutes: 30)))}',
    'SUMMARY:${escape(title)}',
    'DESCRIPTION:${escape(url)}',
    'BEGIN:VALARM',
    'TRIGGER:PT0S',
    'ACTION:DISPLAY',
    'DESCRIPTION:${escape(title)}',
    'END:VALARM',
    'END:VEVENT',
    'END:VCALENDAR',
    ''
  ].join('\r\n');
  try {
    await saveBytes(
        mime: 'text/calendar;charset=utf-8',
        fileName: 'careertwin-$id.ics',
        bytes: Uint8List.fromList(utf8.encode(calendar)));
  } catch (_) {
    if (messenger.mounted)
      messenger.showSnackBar(
          const SnackBar(content: Text('Calendar file could not be saved.')));
  }
}

class StudyReminders extends StatefulWidget {
  final String uid;
  const StudyReminders(this.uid, {super.key});
  @override
  State<StudyReminders> createState() => _StudyRemindersState();
}

class _StudyRemindersState extends State<StudyReminders> {
  StreamSubscription<QuerySnapshot<RecordMap>>? subscription;
  List<QueryDocumentSnapshot<RecordMap>> rows = [];
  Timer? timer;
  final shown = <String>{};
  @override
  void initState() {
    super.initState();
    subscription =
        reminders(widget.uid).orderBy('due').snapshots().listen((snapshot) {
      rows = snapshot.docs;
      update();
    }, onError: (_) {
      if (mounted) setState(() => rows = []);
    });
  }

  void update() {
    timer?.cancel();
    if (!mounted) return;
    setState(() {});
    for (final row in rows) {
      final due = (row['due'] as Timestamp).toDate();
      final delay = due.difference(DateTime.now());
      if (delay > Duration.zero) {
        // A browser timer over roughly 24 days can overflow into a busy loop.
        const day = Duration(days: 1);
        timer = Timer(delay > day ? day : delay, update);
        break;
      }
      if (shown.add(row.id) && delay > const Duration(minutes: -20)) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Time for ${row['title']}'),
            action: SnackBarAction(
                label: 'Open', onPressed: () => open(row.data()))));
      }
    }
  }

  void open(RecordMap data) {
    final link = postingLink(data['url']);
    if (link != null) launchUrl(link, mode: LaunchMode.externalApplication);
  }

  @override
  void dispose() {
    timer?.cancel();
    subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return Card(
        child: ExpansionTile(
            initiallyExpanded: true,
            title: Text('Study reminders · ${rows.length}'),
            children: [for (final row in rows) reminder(row)]));
  }

  Widget reminder(QueryDocumentSnapshot<RecordMap> row) {
    final due = (row['due'] as Timestamp).toDate();
    return ListTile(
        title: Text(row['title']),
        subtitle: Text(
            '${due.isBefore(DateTime.now()) ? "Due · " : ""}${dayStamp(due)} · ${TimeOfDay.fromDateTime(due).format(context)}'),
        onTap: () => open(row.data()),
        trailing: PopupMenuButton<String>(
            onSelected: (value) async {
              final messenger = ScaffoldMessenger.of(context);
              if (value == 'calendar') {
                await exportReminder(
                    messenger, row.id, row['title'], due, row['url']);
              } else {
                try {
                  await row.reference.delete();
                } catch (_) {
                  if (mounted)
                    messenger.showSnackBar(const SnackBar(
                        content: Text('Could not clear this reminder.')));
                }
              }
            },
            itemBuilder: (_) => const [
                  PopupMenuItem(
                      value: 'calendar', child: Text('Save calendar alert')),
                  PopupMenuItem(value: 'done', child: Text('Done / remove')),
                ]));
  }
}
