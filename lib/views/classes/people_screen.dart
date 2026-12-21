import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/class_service.dart';
import '../../services/opportunity_match.dart';
import '../../services/student_records_service.dart';
import '../../widgets/work_evidence.dart';
import '../../theme/app_theme.dart';
import '../planner/posting_form.dart';
import '../recruiter/workshop_planner.dart';
import 'classes_screen.dart';

List<RecordMap> sources(RecordMap p) =>
    (p['classes'] as List).cast<RecordMap>();
String joinValues(Iterable<dynamic> values) => values
    .where((v) => v != null && v.toString().trim().isNotEmpty)
    .join(' · ');

class PeopleScreen extends StatefulWidget {
  final RecordMap? room;
  const PeopleScreen({super.key, this.room});
  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  List<RecordMap> people = [];
  final stars = <String>{};
  String search = '';
  RecordMap? criteria;
  bool loading = true, onlyMatches = false, starred = false;
  String? error;
  String? get code => widget.room?['code'];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      people = [];
      error = null;
    });
    try {
      final results = await ClassService.people(code);
      if (mounted) setState(() => people = results);
    } catch (e) {
      if (mounted) setState(() => error = classError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void toast(String msg) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> compare() async {
    try {
      final catalog = await RoleCatalog.load();
      if (!mounted) return;
      final result = await Navigator.push<RecordMap>(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  PostingForm(catalog: catalog, initial: criteria)));
      if (result != null && mounted)
        setState(() {
          criteria = result;
          onlyMatches = false;
        });
    } catch (e) {
      toast(classError(e));
    }
  }

  Future<void> post() async {
    if (postingLink(criteria?['sourceUrl']) == null) {
      toast('Edit the job and add an official https:// link first.');
      return;
    }
    final data = {
      ...criteria!,
      'active': true,
      'createdBy': FirebaseAuth.instance.currentUser!.uid
    };
    if (!OpportunityMatch.activeDrive(data)) {
      toast('Choose a current or future deadline.');
      return;
    }
    if (!await confirm(
        context,
        'Post this job?',
        'Members of ${widget.room!["name"]} will see ${data["role"]} in the opportunity planner. Students with class email alerts will be notified. Check the requirements and source first.',
        'Post job')) return;
    try {
      final ref = FirebaseFirestore.instance
          .collection('classrooms')
          .doc(code)
          .collection('drives')
          .doc();
      await ref.set({...data, 'id': ref.id});
      toast('Job posted to this class.');
    } catch (e) {
      toast(classError(e));
    }
  }

  Future<void> open(RecordMap p) async {
    try {
      final record =
          await ClassService.record(sources(p).first['code'], p['id']);
      if (!mounted) return;
      await Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => _RecordPage(person: record, rooms: sources(p))));
    } catch (e) {
      toast(classError(e));
    }
    if (mounted) await load();
  }

  @override
  Widget build(BuildContext context) {
    final cohort = [
      for (final p in people) OpportunityMatch(p, criteria ?? {})
    ];
    final shown = cohort.where((m) {
      final p = m.student;
      return (!onlyMatches || m.matches) &&
          (!starred || stars.contains(p['id'])) &&
          keyOf(joinValues([
            p['name'],
            p['target_role'],
            p['email'],
            p['department'],
            ...m.known,
            ...sources(p).map((c) => c['name'])
          ])).contains(search);
    }).toList()
      ..sort((a, b) {
        if (a.matches != b.matches) return a.matches ? -1 : 1;
        final covered = b.covered.compareTo(a.covered);
        if (covered != 0) return covered;
        return (b.student['career_readiness'] as num)
            .compareTo(a.student['career_readiness'] as num);
      });
    final average = people.isEmpty
        ? 0
        : (people.fold<num>(0, (n, p) => n + p['career_readiness']) /
                people.length)
            .round();
    final gaps = <String, int>{};
    for (final p in people) {
      for (final skill in words(p['skill_gap'])) {
        gaps.update(skill, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    final ranked = gaps.keys.toList()
      ..sort((a, b) => gaps[b]!.compareTo(gaps[a]!));
    return Scaffold(
        appBar: AppBar(
            title: Text(widget.room?['name'] ?? 'All students'),
            actions: [
              IconButton(
                  onPressed: loading ? null : load,
                  tooltip: 'Refresh students',
                  icon: const Icon(Icons.refresh))
            ]),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  if (loading)
                    const LinearProgressIndicator()
                  else if (error != null)
                    Text(error!)
                  else ...[
                    Card(
                        color: AppColors.tertiary,
                        child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: DefaultTextStyle(
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    height: 1.6),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                          '${people.length} ${people.length == 1 ? "student" : "students"}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 24)),
                                      if (people.isEmpty)
                                        const Text(
                                            'Share the class code to start building your group.')
                                      else ...[
                                        Text(
                                            'Average readiness   $average / 100'),
                                        if (ranked.isNotEmpty)
                                          Text(
                                              'Common skill gaps   ${ranked.take(3).map((s) => "$s (${gaps[s]})").join(", ")}'),
                                        const Text(
                                            'Scores reflect the recorded profile and experience. Review the work before making a decision.',
                                            style: TextStyle(fontSize: 13))
                                      ],
                                    ])))),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      FilledButton.icon(
                          onPressed: compare,
                          icon: const Icon(Icons.work_outline),
                          label: Text(criteria == null
                              ? 'Compare with a job'
                              : 'Edit job')),
                      if (criteria != null && code != null)
                        OutlinedButton(
                            onPressed: post,
                            child: const Text('Post job to class')),
                      if (criteria != null)
                        TextButton(
                            onPressed: () => setState(() {
                                  criteria = null;
                                  onlyMatches = false;
                                }),
                            child: const Text('Clear job'))
                    ]),
                    if (criteria != null) ...[
                      const SizedBox(height: 10),
                      Text(
                          joinValues([criteria!['role'], criteria!['company']]),
                          style: Theme.of(context).textTheme.titleMedium),
                      Text(
                          '${cohort.where((m) => m.matches).length} meet the listed criteria. ${words(criteria!["requiredSkills"]).join(", ")}'),
                      if (cohort.isNotEmpty &&
                          words(criteria!['requiredSkills']).isNotEmpty)
                        ExpansionTile(
                            title: const Text(
                                'Plan a workshop for missing skills'),
                            children: [
                              WorkshopPlanner(
                                  key: ValueKey(criteria), cohort: cohort)
                            ])
                    ],
                    const SizedBox(height: 14),
                    TextField(
                        onChanged: (v) => setState(() => search = keyOf(v)),
                        decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText: 'Name, skill, role or class')),
                    Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FilterChip(
                              label: const Text('Starred'),
                              selected: starred,
                              onSelected: (v) => setState(() => starred = v)),
                          if (criteria != null)
                            FilterChip(
                                label: const Text('Matches only'),
                                selected: onlyMatches,
                                onSelected: (v) =>
                                    setState(() => onlyMatches = v)),
                          Text('${shown.length} shown')
                        ]),
                    for (final match in shown) studentCard(match),
                  ]
                ]))));
  }

  Widget studentCard(OpportunityMatch m) {
    final p = m.student, id = p['id'];
    final favorite = stars.contains(id);
    return Card(
        child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            title: Text(p['name'],
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(joinValues([
                p['target_role'],
                if (p['cgpa'] != null) 'CGPA ${p["cgpa"]}',
                'Readiness ${p["career_readiness"]}/100'
              ])),
              Text(sources(p).map((c) => c['name']).join(', ')),
              if (criteria != null) ...[
                Text(
                    '${m.verdict} · ${m.covered}/${m.requirements.length} skills',
                    style: TextStyle(
                        color:
                            m.matches ? AppColors.tertiary : AppColors.primary,
                        fontWeight: FontWeight.bold)),
                if (m.missing.isNotEmpty)
                  Text('Missing · ${m.missing.join(", ")}'),
                if (m.blockers.isNotEmpty || m.unknown.isNotEmpty)
                  Text(joinValues([...m.blockers, ...m.unknown])),
              ] else
                Text(words(p['skills']).take(6).join(', ')),
            ]),
            onTap: () => open(p),
            trailing: IconButton(
                tooltip: 'Star for this session',
                icon: Icon(favorite ? Icons.star : Icons.star_border,
                    color: AppColors.primary),
                onPressed: () => setState(() {
                      if (favorite) {
                        stars.remove(id);
                      } else {
                        stars.add(id);
                      }
                    }))));
  }
}

class _RecordPage extends StatefulWidget {
  final RecordMap person;
  final List<RecordMap> rooms;
  const _RecordPage({required this.person, required this.rooms});
  @override
  State<_RecordPage> createState() => _RecordPageState();
}

class _RecordPageState extends State<_RecordPage> {
  bool busy = false;
  late RecordMap room = widget.rooms.first;
  String get code => room['code'];
  String get uid => widget.person['id'];
  Future<void> run(Future<void> Function() job, String success) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await job();
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(success)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(classError(e))));
        if (e is StateError) Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> message() async {
    final value = await ask(
        context, 'Message ${widget.person["name"]}', 'Message', 'Send',
        length: 2000,
        multiline: true,
        help:
            'Sent from ${room["name"]} to this account only. Students who enable mentor emails also get a private notification.');
    if (value != null)
      await run(() => ClassService.send(code, uid, value), 'Message sent.');
  }

  Future<void> remove() async {
    if (!await confirm(
        context,
        'Remove student?',
        'Remove ${widget.person["name"]} from ${room["name"]}?',
        'Remove')) return;
    await run(() async {
      await ClassService.remove(code, uid);
      if (mounted) Navigator.pop(context);
    }, 'Student removed.');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.person;
    final levels = p['skill_levels'] as Map;
    final activities = (p['activities'] as List).cast<RecordMap>();
    return Scaffold(
        appBar: AppBar(title: const Text('Career record')),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 780),
                child: AbsorbPointer(
                    absorbing: busy,
                    child:
                        ListView(padding: const EdgeInsets.all(18), children: [
                      if (busy) const LinearProgressIndicator(),
                      Text(p['name'],
                          style: Theme.of(context).textTheme.headlineMedium),
                      SelectableText(p['email'] ?? ''),
                      if (widget.rooms.length > 1)
                        DropdownButton<RecordMap>(
                            isExpanded: true,
                            value: room,
                            items: [
                              for (final c in widget.rooms)
                                DropdownMenuItem(
                                    value: c, child: Text(c['name']))
                            ],
                            onChanged: (c) => setState(() => room = c!))
                      else
                        Text(room['name']),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        FilledButton.icon(
                            onPressed: message,
                            icon: const Icon(Icons.mail_outline),
                            label: const Text('Message')),
                        OutlinedButton.icon(
                            icon: const Icon(Icons.download),
                            label: const Text('Download CSV'),
                            onPressed: () => run(() async {
                                  final record =
                                      await ClassService.record(code, uid);
                                  await StudentRecordsService()
                                      .exportStudentRecord(record);
                                }, 'Record exported.'))
                      ]),
                      const Divider(height: 32),
                      Text('${p["career_readiness"]}/100 · ${p["status"]}',
                          style: Theme.of(context).textTheme.titleLarge),
                      for (final entry in {
                        'target_role': 'Target role',
                        'collegeName': 'College',
                        'department': 'Department',
                        'batch': 'Batch',
                        'current_semester': 'Semester',
                        'cgpa': 'CGPA',
                        'githubUrl': 'GitHub',
                        'linkedinUrl': 'LinkedIn'
                      }.entries)
                        if ((p[entry.key] ?? '').toString().isNotEmpty)
                          SelectableText('${entry.value} · ${p[entry.key]}'),
                      const SizedBox(height: 16),
                      Text('Skills',
                          style: Theme.of(context).textTheme.titleLarge),
                      Wrap(spacing: 6, children: [
                        for (final s in unique([
                          ...words(p['skills']),
                          ...levels.keys.map((k) => k.toString())
                        ]))
                          Chip(
                              label: Text(
                                  levels[s] == null ? s : '$s · ${levels[s]}%'))
                      ]),
                      if (words(p['skill_gap']).isNotEmpty)
                        Text('To build · ${words(p["skill_gap"]).join(", ")}'),
                      const SizedBox(height: 18),
                      Text('Experience (${activities.length})',
                          style: Theme.of(context).textTheme.titleLarge),
                      for (final a in activities)
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                          joinValues(
                                              [a['title'], a['organization']]),
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium),
                                      Text(joinValues([
                                        a['type'],
                                        if (a['semester'] != null)
                                          'Semester ${a["semester"]}',
                                        a['startDate'],
                                        (a['completionDate'] ?? '') != ''
                                            ? a['completionDate']
                                            : a['dateLabel'] ?? a['date']
                                      ])),
                                      WorkEvidence(a),
                                      if (a['certificateStatus'] != null)
                                        Text(
                                            'Reported certificate screening · ${a["certificateStatus"]}')
                                    ]))),
                      if (room['role'] == 'Mentor1')
                        TextButton(
                            onPressed: remove,
                            child: const Text('Remove from class'))
                    ])))));
  }
}
