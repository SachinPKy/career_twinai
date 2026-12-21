import 'dart:async';
import '../alerts/notification_center.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/student_provider.dart';
import '../../services/daily_schedule_service.dart';
import '../../services/opportunity_match.dart';

class DailyScheduleWidget extends StatefulWidget {
  const DailyScheduleWidget({super.key});
  @override
  State<DailyScheduleWidget> createState() => _DailyScheduleWidgetState();
}

class _DailyScheduleWidgetState extends State<DailyScheduleWidget> {
  Timer? rollover;
  String? currentKey;
  late DailyScheduleService service;
  late Stream<DocumentSnapshot<RecordMap>> stream;

  @override
  void dispose() {
    rollover?.cancel();
    super.dispose();
  }

  void connect(String uid, DateTime now) {
    final day = dayStamp(now);
    final key = '$uid/$day';
    if (currentKey == key) return;
    currentKey = key;
    service = DailyScheduleService(uid, day);
    stream = service.watch();
    rollover?.cancel();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    rollover = Timer(tomorrow.difference(now), () {
      if (mounted) setState(() {});
    });
  }

  Future<void> save(Future<void> pending) async {
    try {
      await pending;
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not save this change to your checklist.')));
    }
  }

  Future<void> add() async {
    var task = '';
    final owner = currentKey;
    final title = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Add a task for today'),
                content: TextField(
                    autofocus: true,
                    maxLength: 180,
                    maxLines: 2,
                    onChanged: (v) => task = v,
                    decoration: const InputDecoration(
                        hintText: 'Ask a mentor to review my project')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, task.trim()),
                      child: const Text('Add task'))
                ]));
    if (mounted && currentKey == owner && title != null && title.isNotEmpty)
      await save(service.add(title));
  }

  @override
  Widget build(BuildContext context) {
    final student = context.watch<StudentProvider>();
    final profile = student.profile;
    if (profile.uid.isEmpty) return const SizedBox.shrink();
    connect(profile.uid, DateTime.now());
    final gaps = student.skillGapAnalysis?.missingSkills ??
        words(student.backendDigitalTwin?['skill_gap']);
    final suggestion = profile.careerPath.trim().isEmpty
        ? 'Compare a role in the opportunity planner'
        : gaps.isNotEmpty
            ? 'Practise ${gaps.first} with a small exercise'
            : 'Choose a piece of work to support your goal of ${profile.careerPath}';
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: StreamBuilder<DocumentSnapshot<RecordMap>>(
                key: ValueKey(currentKey),
                stream: stream,
                builder: (context, snapshot) {
                  final doc = snapshot.data;
                  final custom = words(doc?.data()?['tasks']);
                  final tasks = {
                    ...custom,
                    suggestion,
                    'Ask for feedback on one piece of work'
                  };
                  final checked = words(doc?.data()?['completed']).toSet();
                  final count = tasks.intersection(checked).length;
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                              child: Text('Today’s checklist',
                                  style:
                                      Theme.of(context).textTheme.titleLarge)),
                          TextButton.icon(
                              onPressed: doc == null ? null : add,
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Task'))
                        ]),
                        TextButton.icon(
                            icon:
                                const Icon(Icons.alarm_add_outlined, size: 18),
                            label: const Text('Task email reminders'),
                            onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => NotificationCenter(
                                        uid: profile.uid, openEmail: true)))),
                        if (snapshot.hasError)
                          const Text(
                              'Checklist unavailable. Check your connection and campus permissions.')
                        else if (doc == null)
                          const LinearProgressIndicator()
                        else ...[
                          Text(
                              '$count of ${tasks.length} done${doc.metadata.hasPendingWrites ? " · Syncing" : doc.metadata.isFromCache ? " · Cached" : ""}'),
                          const SizedBox(height: 10),
                          LinearProgressIndicator(
                              value: count / tasks.length,
                              minHeight: 5,
                              borderRadius: BorderRadius.circular(4)),
                          const SizedBox(height: 6),
                          for (final item in tasks)
                            CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                title: Text(item,
                                    style: TextStyle(
                                        fontSize: 14,
                                        decoration: checked.contains(item)
                                            ? TextDecoration.lineThrough
                                            : TextDecoration.none)),
                                value: checked.contains(item),
                                onChanged: (value) =>
                                    save(service.check(item, value == true)),
                                secondary: custom.contains(item)
                                    ? IconButton(
                                        tooltip: 'Remove task',
                                        icon: const Icon(Icons.close, size: 18),
                                        onPressed: () =>
                                            save(service.remove(item)))
                                    : null),
                        ]
                      ]);
                })));
  }
}
