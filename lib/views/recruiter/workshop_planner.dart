import 'package:flutter/material.dart';
import '../../services/opportunity_match.dart';
import '../../theme/app_theme.dart';

/// Counts include a student once per requirement, after non-skill cutoffs.
class WorkshopPlanner extends StatefulWidget {
  final List<OpportunityMatch> cohort;
  final bool example;
  const WorkshopPlanner(
      {super.key, required this.cohort, this.example = false});
  @override
  State<WorkshopPlanner> createState() => _WorkshopPlannerState();
}

class _WorkshopPlannerState extends State<WorkshopPlanner> {
  final chosen = <String>{};
  int budget = 1;
  bool suggested = false;

  @override
  Widget build(BuildContext context) {
    final eligible = widget.cohort
        .where((m) => m.unknown.isEmpty && m.blockers.isEmpty)
        .toList();
    final unknown = widget.cohort
        .where((m) => m.unknown.isNotEmpty && m.blockers.isEmpty)
        .length;
    final blocked = widget.cohort.length - unknown - eligible.length;
    final counts = <String, int>{};
    for (final m in eligible) {
      for (final s in m.missing) {
        counts.update(s, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    final ranked = counts.keys.toList()
      ..sort((a, b) {
        final count = counts[b]!.compareTo(counts[a]!);
        return count != 0 ? count : a.compareTo(b);
      });
    final offerOptimizer = ranked.length <= 16;
    final active = suggested && offerOptimizer
        ? _bestTopics(eligible, ranked, budget)
        : chosen.intersection(ranked.toSet());
    final additional = eligible
        .where((m) => m.missing.isNotEmpty && active.containsAll(m.missing))
        .length;
    final reached =
        eligible.where((m) => m.missing.any(active.contains)).length;
    final ready = eligible.where((m) => m.matches).length;
    return Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(18),
        width: double.infinity,
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: AppColors.surfaceContainerLow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Plan a workshop',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
              'Academic and deadline checks for ${widget.cohort.length} ${widget.example ? "example" : "shared"} profiles'),
          const SizedBox(height: 8),
          Wrap(spacing: 14, runSpacing: 6, children: [
            Text('${eligible.length} passed',
                style: const TextStyle(
                    fontWeight: FontWeight.bold, color: AppColors.tertiary)),
            Text('$blocked outside criteria'),
            Text('$unknown incomplete'),
          ]),
          const Divider(height: 20),
          const SizedBox(height: 10),
          if (ranked.isEmpty)
            Text(eligible.isEmpty
                ? 'No profiles available for a skills comparison.'
                : 'No remaining skill gaps for these profiles.')
          else ...[
            if (offerOptimizer) ...[
              Text('How many topics can you teach?',
                  style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (var i = 1; i <= 3 && i <= ranked.length; i++)
                      ChoiceChip(
                          label: Text('$i'),
                          selected: i == budget,
                          onSelected: (_) => setState(() {
                                budget = i;
                                suggested = false;
                                chosen.clear();
                              })),
                    FilledButton(
                        onPressed: () => setState(() => suggested = true),
                        child: const Text('Suggest topics')),
                  ]),
              const SizedBox(height: 10),
              Text(suggested
                  ? 'Best fit for ${budget == 1 ? "one topic" : "up to $budget topics"}. We prioritise complete matches, then the number of students helped.'
                  : 'Compare all combinations within your limit or pick skills manually below.'),
              const Divider(height: 24),
            ],
            const Text('Students missing each skill'),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final s in ranked)
                FilterChip(
                    label: Text('$s  ·  ${counts[s]}'),
                    selected: active.contains(s),
                    onSelected: (v) => setState(() {
                          if (suggested) {
                            chosen
                              ..clear()
                              ..addAll(active);
                            suggested = false;
                          }
                          if (v) {
                            chosen.add(s);
                          } else {
                            chosen.remove(s);
                          }
                        }))
            ]),
            const Divider(height: 22),
            Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: const Color(0xfffcfffd),
                    border: Border.all(color: const Color(0xffdae8e0))),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          '${ready + additional} of ${eligible.length} could meet all criteria',
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 12),
                      Semantics(
                          label:
                              'Current matches $ready, potential additional matches $additional, remaining gaps ${eligible.length - ready - additional}',
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                  height: 12,
                                  child: Row(children: [
                                    if (ready > 0)
                                      Expanded(
                                          flex: ready,
                                          child: const ColoredBox(
                                              color: AppColors.tertiary,
                                              child: SizedBox.expand())),
                                    if (additional > 0)
                                      Expanded(
                                          flex: additional,
                                          child: const ColoredBox(
                                              color: AppColors.primary,
                                              child: SizedBox.expand())),
                                    if (eligible.length > additional + ready)
                                      Expanded(
                                          flex: eligible.length -
                                              additional -
                                              ready,
                                          child: const ColoredBox(
                                              color: AppColors
                                                  .surfaceContainerHighest,
                                              child: SizedBox.expand())),
                                  ])))),
                      const SizedBox(height: 10),
                      Wrap(spacing: 18, runSpacing: 6, children: [
                        Text(
                            '$ready current ${ready == 1 ? "match" : "matches"}',
                            style: const TextStyle(
                                color: AppColors.tertiary,
                                fontWeight: FontWeight.bold)),
                        Text('+$additional potential',
                            style: const TextStyle(
                                color: AppColors.primary,
                                fontWeight: FontWeight.bold)),
                        Text(
                            '${eligible.length - ready - additional} still missing skills')
                      ]),
                      const SizedBox(height: 10),
                      Text(active.isEmpty
                          ? 'Select a topic to see the estimated change.'
                          : 'At least one gap closes for $reached ${reached == 1 ? "student" : "students"} if everyone learns all selected skills. This scenario leaves student records unchanged.'),
                    ])),
            if (widget.example) ...[
              const SizedBox(height: 12),
              for (final m in widget.cohort)
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: CircleAvatar(
                        radius: 14, child: Text(m.student['label'])),
                    title: Text(m.blockers.isNotEmpty
                        ? m.blockers.first
                        : m.unknown.isNotEmpty
                            ? 'CGPA missing'
                            : m.missing.isEmpty
                                ? 'Already meets the criteria'
                                : 'Missing ${m.missing.join(", ")}'),
                    subtitle: Text(!eligible.contains(m)
                        ? 'Excluded from the estimate'
                        : m.matches
                            ? 'Current match'
                            : active.containsAll(m.missing)
                                ? 'Potential additional match'
                                : m.missing.any(active.contains)
                                    ? 'Partial progress'
                                    : 'No change'),
                    trailing: Icon(
                        eligible.contains(m) && active.containsAll(m.missing)
                            ? Icons.check_circle_outline
                            : Icons.remove,
                        color: eligible.contains(m) &&
                                active.containsAll(m.missing)
                            ? AppColors.tertiary
                            : AppColors.onSurfaceVariant)),
            ],
            if (active.isNotEmpty) ...[
              const SizedBox(height: 10),
              ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Suggested practical exercises'),
                  children: [
                    for (final s in ranked.where(active.contains))
                      ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(s),
                          subtitle: Text(practiceTask(s)))
                  ])
            ]
          ]
        ]));
  }
}

/// Exhaustive search for a small topic budget. Compress identical gap sets so
/// a large class does not trigger a full student scan for every combination.
Set<String> _bestTopics(
    List<OpportunityMatch> eligible, List<String> ranked, int limit) {
  final bits = {for (int i = 0; i < ranked.length; i++) ranked[i]: 1 << i};
  final groups = <int, int>{};
  for (final m in eligible) {
    final gaps = m.missing.fold<int>(0, (mask, s) => mask | bits[s]!);
    if (gaps != 0) groups.update(gaps, (n) => n + 1, ifAbsent: () => 1);
  }
  int best = 0, complete = 0, reach = 0, size = 0;
  void search(int start, int mask, int used) {
    for (var i = start; i < ranked.length; i++) {
      final topics = mask | (1 << i);
      var covered = 0, touched = 0;
      for (final group in groups.entries) {
        final trained = topics & group.key;
        if (trained == group.key) covered += group.value;
        if (trained != 0) touched += group.value;
      }
      if (covered > complete ||
          covered == complete &&
              (touched > reach || touched == reach && used + 1 < size)) {
        complete = covered;
        reach = touched;
        best = topics;
        size = used + 1;
      }
      if (used + 1 < limit) search(i + 1, topics, used + 1);
    }
  }

  search(0, 0, 0);
  return {
    for (final skill in ranked)
      if ((bits[skill]! & best) != 0) skill
  };
}

void openWorkshopExample(BuildContext context) {
  Navigator.push(
      context, MaterialPageRoute(builder: (_) => const _WorkshopExample()));
}

class _WorkshopExample extends StatelessWidget {
  const _WorkshopExample();

  @override
  Widget build(BuildContext context) {
    const drive = {
      'requiredSkills': ['Python', 'SQL', 'Power BI'],
      'minCgpa': 7,
      'minSemester': 5
    };
    final cohort = [
      for (final record in const [
        ('A', 8.2, ['Python', 'SQL', 'Power BI']),
        ('B', 7.3, ['Python', 'SQL']),
        ('C', 7.5, ['Python', 'SQL']),
        ('D', 8.1, ['Python', 'Power BI']),
        ('E', 7.0, ['Python']),
        ('F', 8.0, ['SQL']),
        ('G', 6.5, ['Python', 'SQL']),
        ('H', null, ['SQL', 'Power BI'])
      ])
        OpportunityMatch({
          'label': record.$1,
          'cgpa': record.$2,
          'skills': record.$3,
          'current_semester': 6
        }, drive)
    ];
    return Scaffold(
        appBar: AppBar(title: const Text('Workshop planning')),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
                    children: [
                      Text('PLACEMENT TEAM   /   PRACTICE',
                          style: Theme.of(context)
                              .textTheme
                              .labelLarge
                              ?.copyWith(
                                  color: AppColors.primary,
                                  letterSpacing: 1.2)),
                      const SizedBox(height: 10),
                      Text('Data analyst internship',
                          style: Theme.of(context).textTheme.headlineMedium),
                      const SizedBox(height: 10),
                      const Text(
                          'Eight fictional students in semester 6. This example requires Python, SQL and Power BI, a minimum CGPA of 7 and semester 5 or higher.'),
                      WorkshopPlanner(cohort: cohort, example: true),
                    ]))));
  }
}
