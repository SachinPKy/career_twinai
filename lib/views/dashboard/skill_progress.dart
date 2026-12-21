import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/job_role.dart';
import '../../models/student_profile.dart';
import '../../providers/student_provider.dart';
import '../../services/opportunity_match.dart';
import '../../services/practice_service.dart';
import '../../theme/app_theme.dart';
import '../courses/courses_screen.dart';
import '../practice/practice_screen.dart';
import '../profile/resume_builder_screen.dart';
import '../profile/student_profile_editor_screen.dart';

class SkillProgress extends StatefulWidget {
  final String uid;
  const SkillProgress({required this.uid, super.key});
  @override
  State<SkillProgress> createState() => _SkillProgressState();
}

class _SkillProgressState extends State<SkillProgress> {
  late final history = PracticeService(widget.uid).watch(DateTime.now());
  bool saving = false;
  String filter = 'All';
  bool expanded = false;

  Future<void> rate(String skill, int current) async {
    final provider = context.read<StudentProvider>();
    final choice = await showModalBottomSheet<int>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => SkillRatingSheet(skill: skill, score: current));
    if (!mounted ||
        choice == null ||
        choice == current ||
        widget.uid != provider.profile.uid) return;
    setState(() => saving = true);
    try {
      await provider.rateListedSkill(skill, choice);
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(choice == 0
                ? 'Rating removed. $skill is still listed.'
                : '$skill rated $choice/5.')));
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not save your rating. Try again.')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> change() async {
    final provider = context.read<StudentProvider>();
    final next = await showModalBottomSheet<JobRole>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => CareerPicker(
            profile: provider.profile, roles: provider.availableJobRoles));
    if (next == null || !mounted || next.title == provider.profile.careerPath)
      return;
    setState(() => saving = true);
    try {
      await provider.selectJobRole(next);
      if (mounted)
        setState(() {
          filter = 'All';
          expanded = false;
        });
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not save this role. Try again.')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StudentProvider>();
    final gap = provider.skillGapAnalysis;
    final profile = provider.profile;
    final missing = gap?.missingSkills ?? <String>[];
    final role = gap?.targetRole;
    final records =
        (provider.backendDigitalTwin?['completed_activities'] as List? ?? [])
            .whereType<Map>();
    final evidence = <String, Set<String>>{};
    for (final record in records) {
      for (final skill in words(record['skillsEarned'])) {
        evidence
            .putIfAbsent(canonical(skill), () => {})
            .add(record['title']?.toString() ?? 'Activity');
      }
    }
    final style = Theme.of(context).textTheme;
    final required = unique(role?.requiredSkills ?? []);
    final count =
        required.where((s) => evidence.containsKey(canonical(s))).length;
    final covered = gap?.acquiredSkills.length ?? 0;
    final score = gap?.readinessPercentage ?? 0;
    return Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.surfaceContainerHigh)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                child: Text('Career goal',
                    style: style.labelLarge?.copyWith(
                        color: AppColors.tertiary,
                        fontWeight: FontWeight.w700))),
            if (role != null)
              TextButton.icon(
                  onPressed: saving || provider.availableJobRoles.isEmpty
                      ? null
                      : change,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                  label: const Text('Switch role'))
          ]),
          if (saving) const LinearProgressIndicator(),
          if (provider.roleLibraryFailed)
            TextButton(
                onPressed: provider.loadRoleLibrary,
                child: const Text('Reload career list')),
          if (role == null || gap == null) ...[
            Text(
                profile.careerPath.isEmpty
                    ? 'Which career interests you?'
                    : profile.careerPath,
                style: style.titleLarge),
            const SizedBox(height: 6),
            const Text(
                'Compare your skills with a role to see what to practise next.'),
            const SizedBox(height: 8),
            FilledButton.tonal(
                onPressed: provider.availableJobRoles.isEmpty ? null : change,
                child: const Text('Compare careers')),
          ] else ...[
            Row(children: [
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(role.title,
                        style: style.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800, letterSpacing: -.5)),
                    const SizedBox(height: 4),
                    Text(
                        '$covered of ${required.length} required skills listed'),
                  ])),
              const SizedBox(width: 10),
              SizedBox.square(
                  dimension: 72,
                  child: Stack(fit: StackFit.expand, children: [
                    CircularProgressIndicator(
                        value: score / 100,
                        strokeWidth: 7,
                        backgroundColor: const Color(0xffe8f1ed),
                        color: AppColors.tertiary,
                        strokeCap: StrokeCap.round),
                    Center(
                        child: Text('${score.round()}%',
                            style: style.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppColors.tertiary)))
                  ]))
            ]),
            const SizedBox(height: 16),
            Text(
                'Skill coverage measures what you’ve listed. ${provider.backendDigitalTwin != null ? "$count required skills have a linked activity." : ""}',
                style: style.bodySmall),
            const SizedBox(height: 14),
            if (missing.isNotEmpty)
              Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: const Color(0xfffff3e8),
                      borderRadius: BorderRadius.circular(14)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Next up · ${missing.first}',
                            style: style.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary)),
                        const SizedBox(height: 4),
                        Text(practiceTask(missing.first)),
                        TextButton.icon(
                            onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => CoursesScreen(
                                        userId: widget.uid,
                                        focus: missing,
                                        standalone: true))),
                            icon: const Icon(Icons.school_outlined, size: 17),
                            label: const Text('Find courses'))
                      ]))
            else
              const Text(
                  'All required skills are listed. Review the projects that demonstrate each one.'),
          ],
          const SizedBox(height: 12),
          StreamBuilder<DayLog>(
              stream: history,
              builder: (context, snapshot) {
                final summary =
                    PracticeSummary(snapshot.data ?? {}, DateTime.now());
                final relevant = role == null
                    ? unique([
                        ...profile.skillNames,
                        ...summary.records.map((e) => e['skill'] as String)
                      ])
                    : required;
                final visible = relevant
                    .where((s) =>
                        filter == 'All' ||
                        (filter == 'To build' && missing.contains(s)) ||
                        (filter == 'Listed' && !missing.contains(s)))
                    .toList();
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                          role == null
                              ? 'Your skills'
                              : 'Progress for this role',
                          style: style.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      if (snapshot.hasError)
                        const Text(
                            'Practice history unavailable. Try reconnecting.')
                      else if (!snapshot.hasData)
                        const LinearProgressIndicator()
                      else
                        Text(
                            '${relevant.fold<int>(0, (sum, s) => sum + (summary.recent[canonical(s)] ?? 0))} min in the last 7 days',
                            style: style.bodySmall),
                      if (role != null)
                        Wrap(spacing: 7, children: [
                          for (final f in ['All', 'Listed', 'To build'])
                            ChoiceChip(
                                label: Text(f),
                                selected: filter == f,
                                showCheckmark: false,
                                selectedColor: const Color(0xffdaeee3),
                                onSelected: (_) => setState(() {
                                      filter = f;
                                      expanded = false;
                                    }))
                        ]),
                      if (visible.isEmpty)
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: Text(filter == 'To build'
                                ? 'No missing skills for this role.'
                                : 'Add skills from your résumé or daily check-in.')),
                      for (final skill
                          in visible.take(expanded ? visible.length : 3))
                        SkillLine(
                            key: ValueKey('${role?.id}:$skill'),
                            name: skill,
                            listed: profile.skillNames
                                .map(canonical)
                                .contains(canonical(skill)),
                            rating: profile.skillProficiencies.entries
                                .where(
                                    (r) => canonical(r.key) == canonical(skill))
                                .firstOrNull
                                ?.value,
                            history: snapshot.hasData ? summary : null,
                            rate: saving
                                ? null
                                : (current) => rate(skill, current),
                            work: evidence[canonical(skill)]?.toList() ?? [],
                            checkIn: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => PracticeScreen(
                                        uid: widget.uid, initialSkill: skill))),
                            learn: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => CoursesScreen(
                                        userId: widget.uid,
                                        focus: [skill],
                                        standalone: true)))),
                      if (visible.length > 3)
                        TextButton(
                            onPressed: () =>
                                setState(() => expanded = !expanded),
                            child: Text(expanded
                                ? 'Show fewer skills'
                                : 'See all ${visible.length} skills'))
                    ]);
              }),
          const Divider(),
          Wrap(spacing: 8, children: [
            TextButton.icon(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const StudentProfileEditorScreen())),
                icon: const Icon(Icons.tune, size: 18),
                label: const Text('Edit my skills')),
            TextButton.icon(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const ResumeBuilderScreen())),
                icon: const Icon(Icons.description_outlined, size: 18),
                label: const Text('Update résumé'))
          ])
        ]));
  }
}

class SkillLine extends StatelessWidget {
  final String name;
  final bool listed;
  final List<String> work;
  final int? rating;
  final PracticeSummary? history;
  final VoidCallback checkIn, learn;
  final ValueChanged<int>? rate;
  const SkillLine(
      {super.key,
      required this.name,
      required this.listed,
      required this.rating,
      required this.history,
      required this.work,
      this.rate,
      required this.checkIn,
      required this.learn});
  @override
  Widget build(BuildContext context) {
    final recent = history?.recent[canonical(name)] ?? 0,
        previous = history?.previousBySkill[canonical(name)] ?? 0;
    final score = rating == null
        ? 0
        : rating! > 5
            ? (rating! / 20).round().clamp(1, 5)
            : rating!;
    return ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
            [
              listed ? 'Listed' : 'To build',
              if (history != null) '$recent min this week',
              if (score > 0) 'Rated $score/5'
            ].join(' · '),
            style: Theme.of(context).textTheme.bodySmall),
        children: [
          if (history != null)
            Align(
                alignment: Alignment.centerLeft,
                child: Text(
                    'Previous 7 days · $previous min   (${recent >= previous ? "+" : ""}${recent - previous} min)')),
          if (score > 0)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(
                    value: (score / 5).clamp(0.0, 1.0),
                    color: AppColors.tertiary)),
          const SizedBox(height: 6),
          Align(
              alignment: Alignment.centerLeft,
              child: Text(work.isEmpty
                  ? 'No linked work yet.'
                  : 'Linked work · ${work.join(", ")}')),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            FilledButton.tonal(
                onPressed: checkIn, child: const Text('Log practice')),
            OutlinedButton(onPressed: learn, child: const Text('Learn')),
            if (listed && rate != null)
              TextButton(
                  onPressed: () => rate!(score),
                  child: Text(score > 0 ? 'Edit rating' : 'Rate skill'))
          ])
        ]);
  }
}

class SkillRatingSheet extends StatelessWidget {
  final String skill;
  final int score;
  const SkillRatingSheet({super.key, required this.skill, required this.score});

  @override
  Widget build(BuildContext context) {
    const levels = [
      'Unrated',
      'I know the basics',
      'I can follow a guide',
      'I work independently',
      'I solve unfamiliar tasks',
      'I can mentor others'
    ];
    return SafeArea(
        child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
            children: [
          Text('Rate your $skill skills',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          const Text(
              'Choose the description that fits today. Your self-rating contributes to your portfolio score.'),
          const SizedBox(height: 12),
          for (final i in [1, 2, 3, 4, 5, 0])
            ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                selected: i == score,
                leading: Text(i == 0 ? '—' : '$i/5'),
                title: Text(levels[i]),
                trailing: i == score ? const Icon(Icons.check_circle) : null,
                onTap: () => Navigator.pop(context, i))
        ]));
  }
}

class CareerPicker extends StatefulWidget {
  final StudentProfile profile;
  final List<JobRole> roles;
  const CareerPicker({super.key, required this.profile, required this.roles});
  @override
  State<CareerPicker> createState() => _CareerPickerState();
}

class _CareerPickerState extends State<CareerPicker> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final r in widget.roles)
        if (keyOf([r.title, r.category, ...r.requiredSkills].join(' '))
            .contains(query))
          (
            role: r,
            match: OpportunityMatch(
                widget.profile.toMap(), {'requiredSkills': r.requiredSkills})
          )
    ];
    double fraction(OpportunityMatch m) =>
        m.requirements.isEmpty ? 0 : m.covered / m.requirements.length;
    rows.sort((a, b) => fraction(b.match).compareTo(fraction(a.match)));
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final compact = MediaQuery.sizeOf(context).height - keyboard < 430;
    return SafeArea(
        child: Padding(
            padding: EdgeInsets.fromLTRB(18, 0, 18, keyboard + 8),
            child: SizedBox(
                height: MediaQuery.sizeOf(context).height * .72,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!compact) ...[
                        Text('Compare careers',
                            style: Theme.of(context).textTheme.headlineSmall),
                        const SizedBox(height: 4),
                        const Text(
                            'Choose a role to set your goal. Your skills and history stay with you.'),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                          decoration: const InputDecoration(
                              hintText: 'Search by role or skill',
                              prefixIcon: Icon(Icons.search)),
                          onChanged: (s) => setState(() => query = keyOf(s))),
                      const SizedBox(height: 10),
                      Expanded(
                          child: rows.isEmpty
                              ? const SingleChildScrollView(
                                  child: Text(
                                      'No matching careers. Try a different skill.'))
                              : ListView.builder(
                                  keyboardDismissBehavior:
                                      ScrollViewKeyboardDismissBehavior.onDrag,
                                  itemCount: rows.length,
                                  itemBuilder: (ctx, i) {
                                    final r = rows[i].role, m = rows[i].match;
                                    final active =
                                        keyOf(widget.profile.careerPath) ==
                                            keyOf(r.title);
                                    return Card(
                                        color: active
                                            ? const Color(0xffe3f2e9)
                                            : Colors.white,
                                        child: InkWell(
                                            onTap: () => Navigator.pop(ctx, r),
                                            child: Padding(
                                                padding:
                                                    const EdgeInsets.all(14),
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Row(children: [
                                                        Expanded(
                                                            child: Text(r.title,
                                                                style: const TextStyle(
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    fontSize:
                                                                        16))),
                                                        if (active)
                                                          const Icon(
                                                              Icons
                                                                  .check_circle,
                                                              color: AppColors
                                                                  .tertiary),
                                                        const SizedBox(
                                                            width: 8),
                                                        Text(
                                                            '${(100 * fraction(m)).round()}%',
                                                            style: const TextStyle(
                                                                color: AppColors
                                                                    .tertiary,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700))
                                                      ]),
                                                      const SizedBox(height: 8),
                                                      LinearProgressIndicator(
                                                          value: fraction(m),
                                                          color: AppColors
                                                              .tertiary,
                                                          backgroundColor: AppColors
                                                              .surfaceContainerHigh),
                                                      const SizedBox(height: 8),
                                                      Text(
                                                          '${m.covered} of ${m.requirements.length} skills listed'),
                                                      if (m.missing.isNotEmpty)
                                                        Text(
                                                            'To build · ${m.missing.join(", ")}',
                                                            style: Theme.of(
                                                                    context)
                                                                .textTheme
                                                                .bodySmall)
                                                    ]))));
                                  }))
                    ]))));
  }
}
