import '../../services/class_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/student_provider.dart';
import '../../services/student_activity_service.dart';
import '../../services/daily_schedule_service.dart';
import '../recruiter/workshop_planner.dart';
import '../../services/opportunity_match.dart';
import '../../theme/app_theme.dart';
import '../courses/student_experience_screen.dart';
import '../profile/student_profile_editor_screen.dart';
import 'posting_form.dart';

const _green = Color(0xff185744);
const _ink = Color(0xff30201b);
const _muted = Color(0xff685851);
const _statuses = [
  'Saved',
  'Preparing',
  'Applied',
  'Interview',
  'Offer',
  'Closed'
];

class OpportunityScreen extends StatefulWidget {
  final String? uid;
  final String? initialRoleId;
  const OpportunityScreen({super.key, this.uid, this.initialRoleId});
  @override
  State<OpportunityScreen> createState() => _OpportunityScreenState();
}

class _OpportunityScreenState extends State<OpportunityScreen> {
  bool get guest => widget.uid == null;
  final catalogFuture = RoleCatalog.load();
  final skills = TextEditingController(text: 'Python, SQL');
  final cgpa = TextEditingController(text: '7.8');
  final semester = TextEditingController(text: '6');
  final dept = TextEditingController(text: 'CSE');
  List<RecordMap> activities = [], drives = [], plans = [];
  StreamSubscription<List<RecordMap>>? history;
  StreamSubscription<QuerySnapshot<RecordMap>>? saved;
  final feeds = <StreamSubscription<QuerySnapshot<RecordMap>>>[];
  final listings = <String, List<RecordMap>>{};
  Future<void> watchJobs() async {
    void subscribe(String key, String path, String title) {
      feeds.add(FirebaseFirestore.instance
          .collection(path)
          .where('active', isEqualTo: true)
          .snapshots()
          .listen((snapshot) {
        if (!mounted) return;
        setState(() {
          listings[key] = [
            for (final d in snapshot.docs)
              if (OpportunityMatch.activeDrive(d.data()))
                {...d.data(), 'driveId': d.id, 'origin': title}
          ];
          updateJobs();
        });
      }, onError: (_) {
        if (mounted)
          setState(() {
            listings.remove(key);
            updateJobs();
            errors.add('job listings');
          });
      }));
    }

    subscribe('legacy', 'drives', 'Campus drive');
    if (FirebaseAuth.instance.currentUser?.emailVerified != true) return;
    try {
      final classes = await ClassService.list();
      if (!mounted) return;
      for (final c in classes) {
        subscribe(c['code'], 'classrooms/${c["code"]}/drives', c['name']);
      }
    } catch (_) {
      if (mounted) setState(() => errors.add('class jobs'));
    }
  }

  void updateJobs() {
    drives = listings.values.expand((items) => items).toList()
      ..sort((a, b) => (closingDate(a['deadline']) ?? DateTime(9999))
          .compareTo(closingDate(b['deadline']) ?? DateTime(9999)));
  }

  RecordMap? current;
  final errors = <String>{};
  bool busy = false, historyReady = false;
  int weekly = 4;
  static const example = <String, dynamic>{
    'role': 'Data analyst intern',
    'origin': 'Practice example',
    'requiredSkills': ['Python', 'SQL', 'Power BI'],
    'minCgpa': 7,
    'minSemester': 5,
  };

  CollectionReference<RecordMap> get applications => FirebaseFirestore.instance
      .collection('students')
      .doc(widget.uid!)
      .collection('applications');

  @override
  void initState() {
    super.initState();
    if (guest) {
      current = {...example};
      historyReady = true;
      return;
    }
    void fail(String section) {
      if (mounted) setState(() => errors.add(section));
    }

    history = StudentActivityService().watchActivities(widget.uid!).listen((v) {
      if (mounted)
        setState(() {
          activities = v;
          historyReady = true;
        });
    }, onError: (_) => fail('work history'));
    watchJobs();
    saved = applications
        .orderBy('changedAt', descending: true)
        .snapshots()
        .listen((v) {
      if (mounted)
        setState(() => plans = [
              for (final d in v.docs) {...d.data(), 'planId': d.id}
            ]);
    }, onError: (_) => fail('saved applications'));
  }

  @override
  void dispose() {
    history?.cancel();
    for (final feed in feeds) {
      feed.cancel();
    }
    saved?.cancel();
    for (final c in [skills, cgpa, semester, dept]) {
      c.dispose();
    }
    super.dispose();
  }

  void notify(String msg) {
    if (mounted)
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> open(String url) async {
    final link = postingLink(url);
    if (link == null) return;
    try {
      if (await launchUrl(link, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    notify('Unable to open this link. Check the address.');
  }

  Future<void> edit(RoleCatalog catalog, {bool revise = false}) async {
    final result = await Navigator.push<RecordMap>(
        context,
        MaterialPageRoute(
            builder: (_) => PostingForm(
                catalog: catalog, initial: revise ? current : null)));
    if (result != null && mounted) setState(() => current = result);
  }

  Future<void> save(
      RecordMap target, OpportunityMatch match, String status) async {
    if (busy) return;
    setState(() => busy = true);
    final snapshot = <String, dynamic>{
      for (final key in [
        'role',
        'company',
        'roleId',
        'origin',
        'sourceUrl',
        'minSemester',
        'minCgpa',
        'eligibleDepartments',
        'driveId'
      ])
        if (target[key] != null) key: target[key],
      'deadline': closingDate(target['deadline'])?.toIso8601String(),
      'requiredSkills': match.requirements,
      'status': status,
      'weekly': weekly,
      'baseline': target['baseline'] ?? match.linked.length,
      'firstSaved': target['firstSaved'] ?? dayStamp(DateTime.now()),
    };
    try {
      final id = target['planId'] ??
          (guest
              ? 'local-${DateTime.now().microsecondsSinceEpoch}'
              : applications.doc().id);
      if (guest) {
        plans.removeWhere((e) => e['planId'] == id);
        plans.insert(0, {...snapshot, 'planId': id});
      } else {
        await applications.doc(id).set({
          ...snapshot,
          'changedAt': FieldValue.serverTimestamp()
        }).timeout(const Duration(seconds: 10));
      }
      if (mounted) {
        setState(() => current = {...snapshot, 'planId': id});
        notify(guest
            ? 'Saved for this practice session.'
            : 'Application plan saved.');
      }
    } catch (_) {
      notify('Save unconfirmed. Reconnect and check your tracker.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove(RecordMap plan) async {
    if (busy) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Remove this plan?'),
                content: Text(
                    '${plan["role"]} will leave your tracker. Your experience history stays in your profile.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Remove'))
                ]));
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      if (guest) {
        plans.removeWhere((p) => p['planId'] == plan['planId']);
      } else {
        await applications
            .doc(plan['planId'])
            .delete()
            .timeout(const Duration(seconds: 10));
      }
      if (mounted) setState(() => current = guest ? {...example} : null);
    } catch (_) {
      notify('Could not confirm removal.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> evidence(String skill) async {
    if (!guest) {
      await Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => StudentExperienceScreen(
                  studentId: widget.uid!,
                  initialSkills: [skill],
                  initialSemester: context
                      .read<StudentProvider>()
                      .profile
                      .currentSemesterNum,
                  initialType: 'PROJECT',
                  openForm: true)));
      return;
    }
    var title = "";
    final added = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text('Link work to $skill'),
                content: TextField(
                    onChanged: (v) => title = v,
                    autofocus: true,
                    maxLength: 120,
                    decoration: const InputDecoration(
                        labelText: 'Completed project or course',
                        hintText: 'Campus bus dashboard')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, title.trim()),
                      child: const Text('Link work'))
                ]));
    if (!mounted || added == null || added.isEmpty) return;
    setState(() => activities.insert(0, {
          'title': added,
          'skillsEarned': [skill],
          'completionDate': dayStamp(DateTime.now())
        }));
  }

  Widget card(List<Widget> children, {Color color = Colors.white}) => Container(
      padding: const EdgeInsets.all(20),
      margin: const EdgeInsets.only(bottom: 16),
      width: double.infinity,
      decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xffede2d8))),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: children));
  Widget title(String s) => Text(s,
      style: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.bold,
          color: _ink,
          letterSpacing: -.3));
  Widget note(String s) =>
      Text(s, style: const TextStyle(fontSize: 13, color: _muted, height: 1.5));

  @override
  Widget build(BuildContext context) {
    final profile = guest ? null : context.watch<StudentProvider>().profile;
    final student = <String, dynamic>{
      if (guest) ...{
        'skills': skills.text.split(','),
        'department': dept.text,
        'cgpa': cgpa.text,
        'current_semester': semester.text
      } else
        ...profile!.toMap(),
      'activities': activities,
    };
    return Scaffold(
        appBar: AppBar(title: const Text('Opportunity planner'), actions: [
          if (guest)
            IconButton(
                tooltip: 'Try workshop planning',
                icon: const Icon(Icons.groups_outlined),
                onPressed: () => openWorkshopExample(context))
        ]),
        body: FutureBuilder<RoleCatalog>(
            future: catalogFuture,
            builder: (context, snapshot) {
              if (snapshot.hasError)
                return const Center(
                    child: Text(
                        'The role library could not load. Reopen the planner.'));
              if (!snapshot.hasData)
                return const Center(child: CircularProgressIndicator());
              final catalog = snapshot.data!;
              final roles = catalog.roles;
              final goal = profile?.careerPath.trim() ?? '';
              final hasGoal =
                  roles.any((r) => keyOf(r['title']) == keyOf(goal));
              final role = roles.firstWhere(
                  (r) => widget.initialRoleId != null
                      ? r['id'] == widget.initialRoleId
                      : keyOf(r['title']) == keyOf(goal),
                  orElse: () =>
                      roles.firstWhere((r) => r['id'] == 'data_analyst'));
              final target = current ?? fromRole(role);
              final match = OpportunityMatch(student, target);
              final left = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    card([
                      title('Choose a target'),
                      if (!guest &&
                          current == null &&
                          widget.initialRoleId == null &&
                          !hasGoal)
                        note(
                            'Showing a library example. Choose any role below or paste a posting.'),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                          onPressed: busy ? null : () => edit(catalog),
                          icon: const Icon(Icons.add),
                          label: const Text('Paste a job posting')),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                          isExpanded: true,
                          key: ValueKey(target['roleId'] ?? target['role']),
                          decoration: const InputDecoration(
                              labelText: 'Explore a career path'),
                          value: target['roleId'],
                          items: [
                            for (final r in roles)
                              DropdownMenuItem<String>(
                                  value: r['id'],
                                  child: Text(r['title'],
                                      overflow: TextOverflow.ellipsis))
                          ],
                          onChanged: busy
                              ? null
                              : (v) => setState(() => current = fromRole(
                                  roles.firstWhere((r) => r['id'] == v)))),
                      const SizedBox(height: 10),
                      if (guest)
                        TextButton(
                            onPressed: () =>
                                setState(() => current = {...example}),
                            child: const Text('Use the internship example'))
                      else if (drives.isEmpty)
                        note(
                            'No open jobs loaded. You can compare any external posting.')
                      else ...[
                        title('Job listings'),
                        for (final d in drives)
                          ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(d['role'] ?? 'Open role'),
                              subtitle:
                                  Text('${d['company']} · ${deadlineLabel(d)}'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: busy
                                  ? null
                                  : () => setState(() => current = d))
                      ],
                    ]),
                    if (guest)
                      card([
                        title('Practice profile'),
                        const SizedBox(height: 6),
                        note(
                            'Edit this example or enter your own skills. Changes disappear when you leave the planner.'),
                        const SizedBox(height: 12),
                        input(skills, 'Skills, separated by commas'),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(child: input(cgpa, 'CGPA')),
                          const SizedBox(width: 8),
                          Expanded(child: input(semester, 'Semester'))
                        ]),
                        const SizedBox(height: 12),
                        input(dept, 'Department'),
                        if (activities.isNotEmpty)
                          TextButton(
                              onPressed: () => setState(activities.clear),
                              child: const Text('Clear practice history')),
                      ])
                    else
                      card([
                        title('Your profile'),
                        const SizedBox(height: 6),
                        note(
                            '${profile!.name} · ${profile.semester} · ${profile.currentGpa > 0 ? profile.currentGpa : "Add CGPA"}'),
                        TextButton.icon(
                            onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) =>
                                        const StudentProfileEditorScreen())),
                            icon: const Icon(Icons.edit_outlined, size: 17),
                            label: const Text('Update details'))
                      ]),
                    tracker(student),
                    if (guest)
                      card([
                        title('For placement teams'),
                        const SizedBox(height: 6),
                        note(
                            'With time for one workshop, which topic could help the most students meet a posting?'),
                        const SizedBox(height: 8),
                        TextButton.icon(
                            onPressed: () => openWorkshopExample(context),
                            icon: const Icon(Icons.groups_outlined),
                            label: const Text('Try workshop planning')),
                      ]),
                    card([
                      title('Search official portals'),
                      const SizedBox(height: 8),
                      for (final link in const {
                        'AICTE internships':
                            'https://internship.aicte-india.org/',
                        'National Career Service': 'https://www.ncs.gov.in/',
                        'SWAYAM courses': 'https://swayam.gov.in/'
                      }.entries)
                        ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(link.key),
                            trailing: const Icon(Icons.north_east, size: 18),
                            onTap: () => open(link.value))
                    ])
                  ]);
              final right = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    results(match, catalog),
                    workPlan(match, catalog)
                  ]);
              return Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1160),
                      child: ListView(
                          padding: const EdgeInsets.fromLTRB(18, 12, 18, 36),
                          children: [
                            if (errors.isNotEmpty)
                              card([
                                Text(
                                    'Unavailable: ${errors.join(", ")}. Reopen the planner after reconnecting.')
                              ], color: AppColors.primaryFixed),
                            LayoutBuilder(
                                builder: (context, box) => box.maxWidth >= 820
                                    ? Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                            SizedBox(
                                                width: box.maxWidth * .36,
                                                child: left),
                                            const SizedBox(width: 22),
                                            Expanded(child: right)
                                          ])
                                    : Column(children: [
                                        ...left.children.take(2),
                                        right,
                                        ...left.children.skip(2)
                                      ])),
                          ])));
            }));
  }

  RecordMap fromRole(RecordMap role) => {
        'role': role['title'],
        'roleId': role['id'],
        'origin': 'Career library',
        'requiredSkills': role['required_skills']
      };
  Widget input(TextEditingController controller, String name) => TextField(
      controller: controller,
      maxLines: controller == skills ? 3 : 1,
      minLines: 1,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(labelText: name));

  String deadlineLabel(RecordMap target) {
    final d = closingDate(target['deadline']);
    if (d == null) return 'No deadline listed';
    final today = DateUtils.dateOnly(DateTime.now());

    final n = d.difference(today).inHours / 24;
    return n < 0
        ? 'Closed · ${dayStamp(d)}'
        : n == 0
            ? 'Due today'
            : '${n.round()} days left · ${dayStamp(d)}';
  }

  Widget tracker(RecordMap student) => card([
        title('Application tracker'),
        const SizedBox(height: 6),
        if (plans.isEmpty)
          note(
              'Save a target to track deadlines, interviews and new evidence.'),
        for (final plan in plans)
          Builder(builder: (context) {
            final m = OpportunityMatch(student, plan);
            return ListTile(
                contentPadding: EdgeInsets.zero,
                isThreeLine: true,
                title: Text(plan['role'] ?? 'Saved role',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                    '${plan['status']} · ${deadlineLabel(plan)}\n${m.linked.length} of ${m.requirements.length} linked to work'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: busy
                    ? null
                    : () => setState(() {
                          current = plan;
                          weekly = plan['weekly'] ?? 4;
                        }));
          })
      ]);

  Widget results(OpportunityMatch m, RoleCatalog catalog) {
    final t = m.drive;
    final count = m.requirements.length;
    final source = postingLink(t['sourceUrl']);
    final hasPlan = t['planId'] != null;
    final delta = m.linked.length - (t['baseline'] as int? ?? m.linked.length);
    return Column(children: [
      card([
        Text(
            [t['origin'], t['company']]
                .whereType<String>()
                .where((s) => s.isNotEmpty)
                .join('   /   ')
                .toUpperCase(),
            style: const TextStyle(
                fontSize: 11,
                color: Color(0xffffcead),
                letterSpacing: 1.4,
                fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        Text(t['role'] ?? 'Your target',
            style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                letterSpacing: -.65,
                color: Colors.white)),
        const SizedBox(height: 6),
        Text(
            [m.verdict, if (t['origin'] != 'Career library') deadlineLabel(t)]
                .join('  ·  '),
            style: const TextStyle(color: Colors.white)),
        if (count > 0) ...[
          const SizedBox(height: 22),
          Row(children: [
            Expanded(
                child: Text(
                    '${m.covered} of $count ${count == 1 ? "skill" : "skills"} listed',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold))),
            Text('${(100 * m.covered / count).round()}%',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold))
          ]),
          const SizedBox(height: 8),
          ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                  value: m.covered / count,
                  minHeight: 9,
                  backgroundColor: Colors.white24,
                  color: const Color(0xffffbb88))),
          const SizedBox(height: 9),
          Text(
              historyReady
                  ? '${m.linked.length} linked to completed work${hasPlan ? " · ${delta >= 0 ? "+" : ""}$delta since saving" : ""}'
                  : 'Work history is not available yet',
              style: const TextStyle(color: Color(0xfff6e0d5))),
        ],
      ], color: const Color(0xff52291e)),
      card([
        title('How you compare'),
        const SizedBox(height: 6),
        note(
            'This checks the listed criteria only. Confirm exceptions and other requirements with the employer.'),
        if (m.blockers.isNotEmpty && m.missing.isEmpty)
          const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                  'All skills are listed. Review the remaining criteria before you apply.',
                  style: TextStyle(
                      color: AppColors.primary, fontWeight: FontWeight.bold))),
        if (t['driveId'] != null &&
            hasPlan &&
            !drives.any((d) => d['driveId'] == t['driveId']))
          note(
              'Saved copy only. This drive is no longer in the open list. Check with the placement team.'),
        if (source != null)
          TextButton.icon(
              onPressed: () => open(source.toString()),
              icon: const Icon(Icons.open_in_new, size: 16),
              label:
                  Text('Open ${source.host}', overflow: TextOverflow.ellipsis)),
        for (final line in [...m.blockers, ...m.unknown, ...m.passed])
          Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                Icon(
                    m.passed.contains(line)
                        ? Icons.check_circle_outline
                        : Icons.info_outline,
                    color: m.passed.contains(line) ? _green : AppColors.primary,
                    size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(line))
              ])),
        if (t['origin'] == 'Personal posting' && !hasPlan)
          TextButton(
              onPressed: () => edit(catalog, revise: true),
              child: const Text('Edit requirements')),
        const Divider(height: 26),
        for (final skill in m.requirements) skillRow(m, skill),
        const Divider(height: 26),
        if (hasPlan) ...[
          note('Saved ${t['firstSaved']} · Update your progress'),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final stage in _statuses)
              ChoiceChip(
                  label: Text(stage),
                  selected: stage == t['status'],
                  onSelected: busy ? null : (_) => save(t, m, stage))
          ]),
          TextButton.icon(
              onPressed: busy ? null : () => remove(t),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Remove plan'))
        ] else
          FilledButton.icon(
              onPressed:
                  busy || !historyReady ? null : () => save(t, m, 'Saved'),
              icon: const Icon(Icons.bookmark_border),
              label: Text(
                  guest ? 'Save for this session' : 'Track this opportunity')),
        if (!guest)
          note(
              'Your tracker is private. Saving a plan or changing its stage does not submit an application.'),
      ])
    ]);
  }

  Widget skillRow(OpportunityMatch m, String skill) {
    final items = m.evidence[canonical(skill)] ?? [];
    final known = m.known.contains(canonical(skill));
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          Icon(
              items.isNotEmpty
                  ? Icons.link
                  : known
                      ? Icons.check_circle_outline
                      : Icons.radio_button_unchecked,
              color: known ? _green : AppColors.primary,
              size: 21),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(skill,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: _ink,
                        fontSize: 15)),
                if (items.isEmpty)
                  note(known ? 'Listed on profile only' : 'No record yet'),
                for (final a in items) ...[
                  note('${a['title']} · ${a['completionDate'] ?? a['date']}'),
                  if ((a['outcome'] ?? '').toString().isNotEmpty)
                    note(a['outcome']),
                  if (postingLink(a['workUrl']) != null)
                    TextButton(
                        onPressed: () => open(a['workUrl']),
                        child: const Text('View work'))
                ]
              ])),
          if (items.isEmpty)
            TextButton(
                onPressed: () => evidence(skill),
                child: const Text('Link work')),
        ]));
  }

  Widget workPlan(OpportunityMatch m, RoleCatalog catalog) {
    final steps = catalog.path(m);
    final hours = steps.length * 4;
    final weeks = (hours / weekly).ceil();
    final due = closingDate(m.drive['deadline']);
    final finish =
        DateTime.now().add(Duration(days: (hours * 7 / weekly).ceil()));
    return card([
      title(steps.isEmpty ? 'Prepare your evidence' : 'Your practice plan'),
      const SizedBox(height: 8),
      if (steps.isEmpty)
        note(
            'Pick a project and explain the problem, what you changed and how you measured the result. Link completed work to each relevant skill above.')
      else ...[
        note(
            'Start with prerequisites from the career library. Each step budgets four hours for a first exercise. Mastery will take more practice.'),
        const SizedBox(height: 14),
        Text(
            '$weekly ${weekly == 1 ? "hour" : "hours"} per week  ·  $weeks ${weeks == 1 ? "week" : "weeks"} planned',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        Slider(
            value: weekly.toDouble(),
            min: 1,
            max: 16,
            divisions: 15,
            label: '$weekly h',
            onChanged: (v) => setState(() => weekly = v.round())),
        if (due != null)
          Text(
              dayStamp(finish).compareTo(dayStamp(due)) > 0
                  ? 'At this pace the exercises run past the deadline. Prioritize the first gap and check whether you can apply now.'
                  : 'Estimated exercise finish by ${dayStamp(finish)}.',
              style: const TextStyle(
                  color: AppColors.primary, fontWeight: FontWeight.bold)),
        for (var i = 0; i < steps.length; i++)
          Padding(
              padding: const EdgeInsets.only(top: 16),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(
                    radius: 15,
                    backgroundColor: const Color(0xffdaeae2),
                    child: Text('${i + 1}',
                        style: const TextStyle(color: _green, fontSize: 13))),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(
                          '${steps[i]} · Week ${((i + 1) * 4 / weekly).ceil()}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      if (!m.missing
                          .map(canonical)
                          .contains(canonical(steps[i])))
                        note('Suggested prerequisite'),
                      note(practiceTask(steps[i])),
                      if (!guest)
                        TextButton.icon(
                          icon: const Icon(Icons.playlist_add_check, size: 18),
                          label: const Text('Add to today'),
                          onPressed: () async {
                            final skill = steps[i];
                            try {
                              await DailyScheduleService(
                                      widget.uid!, dayStamp(DateTime.now()))
                                  .add('$skill - ${practiceTask(skill)}')
                                  .timeout(const Duration(seconds: 10));
                              notify('Added to your dashboard checklist.');
                            } catch (_) {
                              notify(
                                  'Save unconfirmed. Check the dashboard after reconnecting.');
                            }
                          },
                        ),
                    ]))
              ])),
        if (m.drive['planId'] != null && weekly != m.drive['weekly'])
          TextButton(
              onPressed:
                  busy ? null : () => save(m.drive, m, m.drive['status']),
              child: const Text('Save weekly hours')),
      ],
      const SizedBox(height: 18),
      OutlinedButton.icon(
          onPressed: () async {
            final lines = [
              m.drive['role'],
              m.drive['sourceUrl'],
              deadlineLabel(m.drive),
              ...m.blockers,
              ...m.unknown,
              '${m.covered}/${m.requirements.length} skills listed · ${m.linked.length} linked to completed work',
              for (final skill in m.linked)
                '$skill — ${m.evidence[canonical(skill)]!.map((a) => a['title']).join(", ")}',
              if (steps.isNotEmpty) 'Practice budget: $weekly hours/week',
              for (final s in steps) '$s — ${practiceTask(s)}'
            ];
            await Clipboard.setData(
                ClipboardData(text: lines.whereType<String>().join('\n')));
            notify('Plan copied. You can paste it into your notes.');
          },
          icon: const Icon(Icons.copy, size: 16),
          label: const Text('Copy plan')),
    ]);
  }
}
