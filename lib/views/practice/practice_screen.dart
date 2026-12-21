import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/student_provider.dart';
import '../../services/opportunity_match.dart';
import '../../services/practice_service.dart';
import '../../services/student_activity_service.dart';
import '../../theme/app_theme.dart';
import '../courses/courses_screen.dart';
import '../courses/student_experience_screen.dart';
import '../planner/posting_form.dart';
import '../planner/opportunity_screen.dart';

class PracticeScreen extends StatefulWidget {
  final String? uid;
  final String? initialSkill;
  const PracticeScreen({super.key, this.uid, this.initialSkill});
  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen>
    with WidgetsBindingObserver {
  bool get local => widget.uid == null;
  late final service = PracticeService(widget.uid);
  RoleCatalog? catalog;
  final log = <String, RecordMap>{};
  List<RecordMap> work = [], plans = [];
  List<String> skills = [];
  RecordMap? custom;
  String? role, planId, skill;
  var count = 20, offset = 0;
  String kind = practiceKinds[1];
  bool add = false, saving = false, loaded = false;
  final errors = <String>{};
  DateTime today = dateOnly(DateTime.now());
  Timer? midnight;
  StreamSubscription<DayLog>? days;
  StreamSubscription<List<RecordMap>>? history;
  StreamSubscription<QuerySnapshot<RecordMap>>? tracker;
  String get stamp => dayStamp(shiftDay(today, -offset));
  RecordMap? get existing {
    final e = skill == null ? null : log[stamp]?[practiceKey(skill!)];
    return e is Map ? RecordMap.from(e) : null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    scroll.dispose();
    midnight?.cancel();
    days?.cancel();
    history?.cancel();
    tracker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) rollover();
  }

  void rollover() {
    final now = dateOnly(DateTime.now());
    if (today != now && mounted) {
      setState(() {
        today = now;
        offset = 0;
        skill = null;
        add = false;
      });
      connect();
    }
  }

  Future<void> load() async {
    try {
      final library = await RoleCatalog.load();
      final data =
          local ? await PracticeService.localData() : <String, dynamic>{};
      if (!mounted) return;
      role = local
          ? data['role']
          : context.read<StudentProvider>().profile.careerPath;
      if (local) {
        skills = words(data['skills']);
        custom = data['target'] is Map ? RecordMap.from(data['target']) : null;
        for (final e in ((data['log'] ?? {}) as Map).entries) {
          log[e.key] = RecordMap.from(e.value);
        }
        loaded = true;
      }
      setState(() => catalog = library);
      connect();
      if (!local) {
        history = StudentActivityService().watchActivities(widget.uid!).listen(
            (rows) {
          if (mounted)
            setState(() {
              work = rows;
              errors.remove('experience history');
            });
        }, onError: (_) => failed('experience history'));
        tracker = FirebaseFirestore.instance
            .collection('students')
            .doc(widget.uid)
            .collection('applications')
            .orderBy('changedAt', descending: true)
            .limit(30)
            .snapshots()
            .listen((rows) {
          if (mounted)
            setState(() {
              plans = [
                for (final d in rows.docs)
                  if (words(d.data()['requiredSkills']).isNotEmpty)
                    {...d.data(), 'planId': d.id}
              ];
              errors.remove('saved postings');
            });
        }, onError: (_) => failed('saved postings'));
      }
    } catch (_) {
      failed('role library or device storage');
    }
  }

  bool _focused = false;
  void connect() {
    midnight?.cancel();
    final next = shiftDay(today, 1);
    midnight = Timer(
        next.difference(DateTime.now()) + const Duration(seconds: 1), rollover);
    if (local) return;
    days?.cancel();
    days = service.watch(today).listen((rows) {
      if (mounted)
        setState(() {
          log
            ..clear()
            ..addAll(rows);
          loaded = true;
          if (!_focused && widget.initialSkill != null) {
            _focused = true;
            choose(widget.initialSkill);
          }
          errors.remove('practice history');
        });
    }, onError: (_) => failed('practice history'));
  }

  void failed(String s) {
    if (mounted) setState(() => errors.add(s));
  }

  void message(String s) {
    if (mounted)
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> store({DayLog? records, List<String>? listed}) =>
      PracticeService.storeLocal({
        'role': role,
        'skills': listed ?? skills,
        'log': records ?? log,
        if (custom != null) 'target': custom
      });
  void choose(String? name) {
    skill = name;
    add = false;
    final old = existing;
    count = practiceMinutes.contains(old?['minutes']) ? old!['minutes'] : 20;
    kind =
        practiceKinds.contains(old?['kind']) ? old!['kind'] : practiceKinds[1];
  }

  Future<void> save({bool remove = false}) async {
    if (saving ||
        skill == null ||
        !loaded ||
        errors.contains('practice history')) return;
    if (dateOnly(DateTime.now()) != today) {
      rollover();
      message('A new day started. Select the day again.');
      return;
    }
    final selected = skill!, date = stamp;
    final record =
        remove ? null : {'skill': selected, 'minutes': count, 'kind': kind};
    final update = add && !remove;
    setState(() => saving = true);
    try {
      if (local) {
        final entries = <String, dynamic>{...?log[date]};
        if (remove) {
          entries.remove(practiceKey(selected));
        } else {
          entries[practiceKey(selected)] = record;
        }
        final copy = {...log, date: entries};
        final next = unique([...skills, if (update) selected]);
        await store(records: copy, listed: next);
        if (!mounted) return;
        log[date] = entries;
        skills = next;
      } else {
        await service.record(date, selected, record, update);
        if (update && mounted)
          await context.read<StudentProvider>().loadStudentProfile(widget.uid!);
      }
      if (mounted) {
        setState(() => choose(null));
        message(remove
            ? 'Daily entry removed. Listed skills are unchanged.'
            : '$selected · $count min saved${update ? " and skill listed" : ""}.');
      }
    } catch (_) {
      message(
          'Save unconfirmed. Reopen your log after reconnecting before trying again.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> chooseRole(String? name) async {
    if (name == null || saving) return;
    final previous = role, oldTarget = custom;
    setState(() => saving = true);
    try {
      if (local) {
        role = name;
        custom = null;
        await store();
      } else {
        final provider = context.read<StudentProvider>();
        await provider.selectJobRole(
            provider.availableJobRoles.firstWhere((r) => r.title == name));
      }
      if (mounted)
        setState(() {
          role = name;
          planId = null;
          choose(null);
        });
    } catch (_) {
      role = previous;
      custom = oldTarget;
      message('Could not save your target.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> posting() async {
    if (!local) {
      await Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => OpportunityScreen(uid: widget.uid)));
      return;
    }
    final result = await Navigator.push<RecordMap>(
        context,
        MaterialPageRoute(
            builder: (_) => PostingForm(catalog: catalog!, initial: custom)));
    if (result == null || !mounted) return;
    final old = custom;
    try {
      custom = result;
      await store();
      if (mounted) setState(() => choose(null));
    } catch (_) {
      custom = old;
      message('Unable to save this target.');
    }
  }

  Future<void> clear() async {
    final consent = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Clear this device’s practice log?'),
                content: const Text(
                    'This removes the local target, skill list and check-ins. Campus records are separate.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Clear local data'))
                ]));
    if (consent != true || !mounted) return;
    try {
      await PracticeService.storeLocal({});
      if (mounted)
        setState(() {
          role = null;
          custom = null;
          skills = [];
          log.clear();
          choose(null);
          offset = 0;
        });
    } catch (_) {
      message('Could not clear the device log.');
    }
  }

  Future<void> moreSkills(List<String> choices) async {
    var text = '';
    final picked = await showModalBottomSheet<String>(
        isScrollControlled: true,
        context: context,
        useSafeArea: true,
        builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
              final results =
                  choices.where((s) => keyOf(s).contains(keyOf(text))).toList();
              return Padding(
                  padding: EdgeInsets.fromLTRB(
                      20, 20, 20, MediaQuery.viewInsetsOf(ctx).bottom + 12),
                  child: SizedBox(
                      height: MediaQuery.sizeOf(ctx).height * 0.51,
                      child: Column(children: [
                        TextField(
                            maxLength: 70,
                            autofocus: true,
                            onChanged: (v) => refresh(() => text = v.trim()),
                            decoration: const InputDecoration(
                                labelText: 'Search or add a skill',
                                prefixIcon: Icon(Icons.search))),
                        Expanded(
                            child: ListView(children: [
                          if (text.isNotEmpty &&
                              !text.contains(',') &&
                              !choices.map(canonical).contains(canonical(text)))
                            ListTile(
                                leading: const Icon(Icons.add),
                                title: Text('Use $text'),
                                onTap: () => Navigator.pop(ctx, text)),
                          for (final name in results)
                            ListTile(
                                title: Text(name),
                                onTap: () => Navigator.pop(ctx, name))
                        ]))
                      ])));
            }));
    if (mounted && picked != null) setState(() => choose(picked));
  }

  Future<void> copyReport(
      PracticeSummary summary, OpportunityMatch match) async {
    final text = [
      'CareerTwin • 7-day practice report ending ${dayStamp(today)}',
      if (match.requirements.isNotEmpty) 'Target: ${match.drive["role"]}',
      '${summary.activeDays} active days • ${summary.total} minutes',
      if (match.requirements.isNotEmpty)
        '${match.covered}/${match.requirements.length} skills listed, ${match.linked.length} linked to work',
      if (summary.nextWeek != null)
        'Next week at this pace: ${summary.nextWeek} practice minutes',
      if (match.missing.isNotEmpty) 'Gaps: ${match.missing.join(", ")}',
      for (final e in summary.records
          .where((e) => e['day'].compareTo(dayStamp(shiftDay(today, -6))) >= 0))
        '${e["day"]} · ${e["skill"]} · ${e["kind"]} · ${e["minutes"]} min',
      'Self-reported. No hiring inference.'
    ];
    try {
      await Clipboard.setData(ClipboardData(text: text.join('\n')));
      message('Report copied. Review before sharing.');
    } catch (_) {
      message('Clipboard unavailable on this device.');
    }
  }

  Widget panel(List<Widget> children) => Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xffede2d8)),
          borderRadius: BorderRadius.circular(20)),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: children));
  Widget title(String s) => Text(s,
      style: Theme.of(context)
          .textTheme
          .titleLarge
          ?.copyWith(fontWeight: FontWeight.bold));
  Widget caption(String s) => Text(s,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.45));
  static const gap = SizedBox(height: 12);
  @override
  Widget build(BuildContext context) {
    final profile = local ? null : context.watch<StudentProvider>().profile;
    final library = catalog;
    if (library == null)
      return Scaffold(
          appBar: AppBar(title: const Text('Skill check-in')),
          body: Center(
              child: errors.isEmpty
                  ? const CircularProgressIndicator()
                  : const Text(
                      'Could not load your practice log. Reopen the app.')));
    final targetName = profile?.careerPath ?? role ?? '';
    final targetRole = library.roles
        .where((r) => keyOf(r['title']) == keyOf(targetName))
        .firstOrNull;
    final plan = plans.where((p) => p['planId'] == planId).firstOrNull;
    final target = plan ??
        custom ??
        <String, dynamic>{
          'role': targetRole?['title'],
          'requiredSkills': targetRole?['required_skills'] ?? []
        };
    final listed = profile?.skillNames ?? skills;
    final m = OpportunityMatch({
      if (profile != null) ...profile.toMap(),
      'skills': listed,
      'activities': work
    }, target);
    final summary = PracticeSummary(log, today);
    final priorities = summary.priorities(m, library);
    final suggestions = unique([
      ...priorities,
      ...summary.records.map((e) => e['skill'] as String),
      ...listed,
      'Python',
      'SQL',
      'Git',
      'Java',
      'Excel',
      'React',
      'Power BI',
      'Communication'
    ]);
    final relevant = m.requirements.isNotEmpty;
    final focus = priorities.isNotEmpty ? priorities.first : suggestions.first;
    final practiced = m.requirements
        .where((s) => summary.recent.containsKey(canonical(s)))
        .length;
    final budget = summary.nextWeek;
    final minutesRemaining = priorities
        .where((s) => !m.known.contains(canonical(s)))
        .fold<int>(
            0,
            (total, s) =>
                total + math.max(0, 240 - (summary.recent[canonical(s)] ?? 0)));
    final weeks = budget == null ? 0 : (minutesRemaining / budget).ceil();
    final theme = Theme.of(context).textTheme;
    final heading = Container(
        padding: const EdgeInsets.all(20),
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
            color: const Color(0xff52291e),
            borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('LAST 7 DAYS',
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xffffcead),
                  letterSpacing: 1.5,
                  fontSize: 11)),
          const SizedBox(height: 6),
          Text('${summary.total} min  ·  ${summary.activeDays} of 7 days',
              style: theme.headlineLarge
                  ?.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 6; i >= 0; i--)
              Expanded(
                  child: Semantics(
                      label:
                          '${summary.minutes[i]} minutes on ${dayStamp(shiftDay(today, -i))}',
                      child: InkWell(
                          onTap: saving
                              ? null
                              : () => setState(() {
                                    offset = i;
                                    choose(null);
                                  }),
                          child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                    summary.minutes[i] == 0
                                        ? '–'
                                        : '${summary.minutes[i]}',
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 12)),
                                const SizedBox(height: 5),
                                AnimatedContainer(
                                    duration: const Duration(milliseconds: 250),
                                    width: 22,
                                    height: 5 +
                                        43 *
                                            summary.minutes[i] /
                                            math.max(
                                                1,
                                                summary.minutes
                                                    .take(7)
                                                    .reduce(math.max)),
                                    decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(6),
                                        color: summary.minutes[i] > 0
                                            ? const Color(0xffa4ebcb)
                                            : Colors.white24)),
                                const SizedBox(height: 6),
                                Text(
                                    i == 0
                                        ? 'Today'
                                        : [
                                            'Mon',
                                            'Tue',
                                            'Wed',
                                            'Thu',
                                            'Fri',
                                            'Sat',
                                            'Sun'
                                          ][shiftDay(today, -i).weekday - 1],
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: i == offset
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                        color: i == offset
                                            ? const Color(0xffffc89b)
                                            : Colors.white70))
                              ]))))
          ]),
          const Divider(height: 28, color: Colors.white24),
          Text(
              summary.nextWeek == null
                  ? 'Log practice on ${3 - summary.activeDays} more ${summary.activeDays == 2 ? "day" : "days"} for a weekly estimate.'
                  : 'At this pace, about ${summary.nextWeek} minutes next week.',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600)),
          if (summary.nextWeek != null)
            const Text(
                'Based on minutes per calendar day since your first entry this week. This estimates practice time only.',
                style: TextStyle(color: Colors.white70, fontSize: 12)),
          if (summary.previous > 0)
            Text('Previous 7 days · ${summary.previous} min',
                style: const TextStyle(color: Colors.white70)),
        ]));

    final logPanel = panel([
      Row(children: [
        Expanded(
            child: title(
                offset == 0 ? 'What did you practise?' : 'Check-in · $stamp')),
        IconButton(
            tooltip: 'Change day',
            icon: const Icon(Icons.calendar_today_outlined),
            onPressed: saving
                ? null
                : () async {
                    final d = await showDatePicker(
                        context: context,
                        initialDate: shiftDay(today, -offset),
                        firstDate: shiftDay(today, -6),
                        lastDate: today);
                    if (d != null && mounted)
                      setState(() {
                        offset = List.generate(7, (i) => shiftDay(today, -i))
                            .indexOf(d)
                            .clamp(0, 6);
                        choose(null);
                      });
                  })
      ]),
      caption(offset == 0
          ? 'Today · Choose one skill and its total time.'
          : 'Editing $stamp. Tap Today on the chart to return.'),
      gap,
      Wrap(spacing: 7, runSpacing: 3, children: [
        for (final s
            in unique([...suggestions.take(8), if (skill != null) skill!]))
          ChoiceChip(
              label: Text(s),
              selected: skill == s,
              onSelected:
                  saving ? null : (v) => setState(() => choose(v ? s : null))),
        ActionChip(
            avatar: const Icon(Icons.search, size: 16),
            label: const Text('More skills'),
            onPressed: saving
                ? null
                : () => moreSkills(
                    unique([...suggestions, ...library.terms.values]))),
      ]),
      if (skill != null) ...[
        const Divider(height: 24),
        Wrap(spacing: 8, children: [
          for (final k in practiceKinds)
            ChoiceChip(
                label: Text(k),
                selected: kind == k,
                onSelected: saving ? null : (_) => setState(() => kind = k))
        ]),
        gap,
        Text('Minutes on $skill', style: theme.titleSmall),
        Wrap(spacing: 6, children: [
          for (final t in practiceMinutes)
            ChoiceChip(
                label: Text('$t'),
                selected: count == t,
                onSelected: saving ? null : (_) => setState(() => count = t))
        ]),
        if (!listed.map(canonical).contains(canonical(skill!)))
          CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: add,
              onChanged: saving ? null : (v) => setState(() => add = v == true),
              title: Text(
                  'List $skill on my ${local ? "device profile" : "Career Twin"}'),
              subtitle: const Text(
                  'Self-reported. No proficiency score is assigned.')),
        if (existing != null)
          caption('Saving replaces the total for this skill on $stamp.'),
        gap,
        FilledButton.icon(
            onPressed: saving || !loaded || errors.contains('practice history')
                ? null
                : () => save(),
            icon: const Icon(Icons.check),
            label: Text(saving
                ? 'Saving…'
                : existing == null
                    ? 'Save $count minutes'
                    : 'Update to $count minutes')),
        if (existing != null)
          TextButton(
              onPressed: saving ? null : () => save(remove: true),
              child: const Text('Remove this entry')),
      ] else ...[
        gap,
        caption(
            'A practice entry tracks effort. You choose when to add a skill to your profile.')
      ]
    ]);
    final targetPanel = panel([
      title('Your target'),
      gap,
      DropdownButtonFormField<String>(
          key: ValueKey((targetRole?['id'], planId, custom?['role'])),
          isExpanded: true,
          value: plan == null && custom == null
              ? (targetRole?['title'] as String?)
              : null,
          decoration: InputDecoration(
              labelText: local ? 'Library role' : 'Your career goal'),
          items: [
            for (final r in library.roles)
              DropdownMenuItem(
                  value: r['title'] as String,
                  child: Text(r['title'], overflow: TextOverflow.ellipsis))
          ],
          onChanged: saving ? null : chooseRole),
      if (!local)
        caption(
            'Choosing a library role updates your profile. A saved posting only changes this comparison.'),
      if (plans.isNotEmpty) ...[
        gap,
        DropdownButtonFormField<String>(
            key: ValueKey(plan?['planId']),
            value: plan?['planId'],
            isExpanded: true,
            decoration:
                const InputDecoration(labelText: 'Compare a saved posting'),
            items: [
              for (final p in plans)
                DropdownMenuItem(
                    value: p['planId'] as String,
                    child: Text(
                        [p['company'], p['role']]
                            .whereType<String>()
                            .join(' · '),
                        overflow: TextOverflow.ellipsis))
            ],
            onChanged: (id) => setState(() {
                  planId = id;
                  choose(null);
                }))
      ],
      if (plan != null)
        TextButton(
            onPressed: () => setState(() => planId = null),
            child: const Text('Return to my career goal')),
      Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
              onPressed: saving ? null : posting,
              icon: const Icon(Icons.work_outline, size: 18),
              label: Text(local
                  ? (custom == null ? 'Compare a job posting' : 'Edit posting')
                  : 'Open opportunity planner'))),
      if (relevant) ...[
        Text(target['role'], style: theme.titleMedium),
        gap,
        Text('${m.covered} of ${m.requirements.length} skills listed',
            style: theme.titleMedium),
        const SizedBox(height: 6),
        LinearProgressIndicator(
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            value: m.covered / m.requirements.length,
            color: AppColors.tertiary),
        gap,
        Text(
            '$practiced practised this week${local ? "" : " · ${m.linked.length} linked to completed work"}'),
        if (plan != null || custom != null) ...[
          if (local && m.unknown.isNotEmpty)
            const Text('Check academic criteria in the full planner.'),
          for (final s in [...m.blockers, if (!local) ...m.unknown])
            Text(s, style: const TextStyle(color: AppColors.primary)),
          if (postingLink(target['sourceUrl']) != null)
            caption(
                'Compare with the original listing. Saved details can change.')
        ],
        if (m.missing.isNotEmpty) ...[
          gap,
          caption('Still to list · ${m.missing.join(", ")}')
        ],
        gap,
        caption(
            'Skill coverage is based on your records. It cannot establish job eligibility or proficiency.'),
      ] else
        caption(
            'Choose a role or bring a real posting to see the skills you still need.'),
      if (local && skills.isNotEmpty) ...[
        gap,
        Text('My skills', style: theme.titleSmall),
        Wrap(spacing: 6, children: [
          for (final s in skills)
            InputChip(
                label: Text(s),
                onDeleted: saving
                    ? null
                    : () async {
                        final updated = [...skills]..remove(s);
                        try {
                          await store(listed: updated);
                          if (mounted) setState(() => skills = updated);
                        } catch (_) {
                          message('Could not save change.');
                        }
                      })
        ])
      ]
    ]);
    final next = panel([
      title(relevant ? 'Next up · $focus' : 'Find a learning path'),
      gap,
      if (relevant && budget != null && minutesRemaining > 0) ...[
        Text(
            'About $weeks ${weeks == 1 ? "week" : "weeks"} of exercises at your current pace.',
            style: theme.titleMedium),
        caption(
            'Budgeting 4 hours per missing skill or prerequisite, less the practice you logged this week. This estimates exercise time, not mastery.'),
        gap,
      ],
      if (relevant) ...[
        if (!m.requirements.map(canonical).contains(canonical(focus)))
          caption('Suggested prerequisite for your target.'),
        Text(practiceTask(focus)),
        gap,
        if (!local)
          OutlinedButton.icon(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => StudentExperienceScreen(
                          studentId: widget.uid!,
                          initialSkills: [focus],
                          initialSemester: profile!.currentSemesterNum,
                          initialType: 'PROJECT',
                          openForm: true))),
              icon: const Icon(Icons.link),
              label: const Text('Link completed work')),
      ] else
        const Text('Browse courses, certification paths and local events.'),
      OutlinedButton.icon(
          onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => CoursesScreen(
                      userId: widget.uid ?? '',
                      focus: priorities,
                      standalone: true))),
          icon: const Icon(Icons.school_outlined),
          label: const Text('Courses & certifications')),
    ]);
    final records = panel([
      title('Practice history'),
      gap,
      caption('Last 28 days · Tap a recent entry to edit it.'),
      if (summary.records.isEmpty) ...[
        gap,
        const Text('Your first check-in will appear here.')
      ],
      for (final r in summary.records.take(12))
        ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(r['skill']),
            subtitle: Text('${r["day"]} · ${r["kind"]}'),
            trailing: Text('${r["minutes"]} min'),
            onTap: saving ||
                    r['day'].compareTo(dayStamp(shiftDay(today, -6))) < 0
                ? null
                : () {
                    setState(() {
                      offset =
                          List.generate(7, (i) => dayStamp(shiftDay(today, -i)))
                              .indexOf(r['day']);
                      choose(r['skill']);
                    });
                    if (scroll.hasClients)
                      scroll.animateTo(0,
                          duration: const Duration(milliseconds: 350),
                          curve: Curves.easeOut);
                  }),
      if (summary.records.length > 12)
        ExpansionTile(title: const Text('Earlier entries'), children: [
          for (final r in summary.records.skip(12))
            ListTile(
                title: Text(r['skill']),
                subtitle: Text('${r["day"]} · ${r["kind"]}'),
                trailing: Text('${r["minutes"]} min'))
        ]),
      if (summary.total > 0)
        TextButton.icon(
            onPressed: () => copyReport(summary, m),
            icon: const Icon(Icons.copy),
            label: const Text('Copy weekly report')),
    ]);
    return Scaffold(
        appBar: AppBar(title: const Text('Daily check-in'), actions: [
          if (local)
            IconButton(
                tooltip: 'Try the opportunity planner',
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const OpportunityScreen())),
                icon: const Icon(Icons.work_outline)),
          if (local)
            IconButton(
                tooltip: 'Clear local data',
                onPressed: saving ? null : clear,
                icon: const Icon(Icons.delete_outline))
        ]),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: ListView(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    children: [
                      if (local)
                        const Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Text(
                                'Private trial · Saved on this device only. Use a personal device and clear your data when finished.')),
                      if (errors.isNotEmpty)
                        Text(
                            'Could not sync ${errors.join(", ")}. Reopen after reconnecting.',
                            style: const TextStyle(color: AppColors.primary)),
                      if (!loaded && !errors.contains('practice history'))
                        const LinearProgressIndicator(),
                      LayoutBuilder(
                          builder: (ctx, box) => box.maxWidth >= 800
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                      Expanded(
                                          flex: 6,
                                          child: Column(children: [
                                            heading,
                                            logPanel,
                                            records
                                          ])),
                                      const SizedBox(width: 16),
                                      Expanded(
                                          flex: 5,
                                          child: Column(
                                              children: [targetPanel, next]))
                                    ])
                              : Column(children: [
                                  heading,
                                  logPanel,
                                  targetPanel,
                                  next,
                                  records
                                ]))
                    ]))));
  }

  final scroll = ScrollController();
}
