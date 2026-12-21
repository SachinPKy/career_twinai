import '../../services/resume_history.dart';
import '../practice/practice_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/student_provider.dart';
import '../../theme/app_theme.dart';
import '../guidance/career_guidance_screen.dart';
import '../simulator/what_if_simulator_screen.dart';
import '../courses/student_experience_screen.dart';
import '../profile/student_profile_editor_screen.dart';
import '../../services/student_activity_service.dart';

class _ReadinessFactor {
  final String key;
  final String label;

  const _ReadinessFactor(this.key, this.label);
}

/// The consolidated student view of their academic-to-career digital twin.
class TwinOverviewScreen extends StatelessWidget {
  const TwinOverviewScreen({super.key});

  static const _readinessFactors = [
    _ReadinessFactor('academic', 'Academic performance'),
    _ReadinessFactor('technical_skills', 'Technical skills'),
    _ReadinessFactor('moocs', 'Courses and certifications'),
    _ReadinessFactor('projects', 'Projects and hackathons'),
    _ReadinessFactor('internships', 'Internships'),
    _ReadinessFactor('workshops', 'Workshops and training'),
    _ReadinessFactor('placement_prep', 'Placement preparation'),
  ];

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StudentProvider>();
    final profile = provider.profile;
    final twin = provider.backendDigitalTwin;
    final gap = provider.skillGapAnalysis;
    final backendScore = twin?['career_readiness'];
    final hasBackendScore = backendScore is num;
    final score = (gap?.readinessPercentage ?? 0.0).clamp(0.0, 100.0);
    final skills = profile.skillNames;
    final backendGaps = twin?['skill_gap'];
    final gaps = gap?.missingSkills ??
        (backendGaps is List && backendGaps.isNotEmpty
            ? backendGaps.map((item) => item.toString()).toList()
            : const <String>[]);
    final nextAction = twin?['next_best_action'];
    final rawBreakdown = twin?['score_breakdown'];
    final scoreBreakdown = rawBreakdown is Map
        ? Map<String, dynamic>.from(rawBreakdown)
        : <String, dynamic>{};
    final suggestedAction =
        nextAction is Map ? nextAction['title']?.toString() : null;
    final firstName = profile.name.trim().split(RegExp(r'\s+')).first;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('My Career Twin',
                              style:
                                  Theme.of(context).textTheme.headlineMedium),
                          const SizedBox(height: 4),
                          Text(
                              '$firstName · ${profile.department} · ${profile.semester}',
                              style: Theme.of(context).textTheme.bodyMedium),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Edit profile',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const StudentProfileEditorScreen()),
                      ),
                      icon: const Icon(Icons.person_outline),
                    ),
                  ],
                ),
                if (provider.isLoadingBackendData) ...[
                  const SizedBox(height: 14),
                  const LinearProgressIndicator(minHeight: 2),
                ],
                if (!profile.isProfileComplete) ...[
                  const SizedBox(height: 12),
                  _panel(
                    context,
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline,
                            color: AppColors.secondary),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                              'Complete your student profile to personalize your career twin.'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    const StudentProfileEditorScreen()),
                          ),
                          child: const Text('Complete'),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                _panel(
                  context,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const CircleAvatar(
                            backgroundColor: AppColors.primaryFixed,
                            child: Icon(Icons.track_changes,
                                color: AppColors.primary),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Career goal',
                                    style:
                                        Theme.of(context).textTheme.bodySmall),
                                Text(
                                    profile.careerPath.isEmpty
                                        ? 'Choose a role'
                                        : profile.careerPath,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                              ],
                            ),
                          ),
                          Text(gap != null ? '${score.round()}%' : '—',
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(color: AppColors.primary)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: score / 100,
                          minHeight: 9,
                          backgroundColor: AppColors.surfaceContainerHigh,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 9),
                      Text(
                        gap == null
                            ? 'Choose a career on Home to compare your skills.'
                            : '${gap.acquiredSkills.length} of ${gap.targetRole.requiredSkills.length} required skills listed',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _metric(
                              context,
                              profile.cgpa > 0
                                  ? profile.cgpa.toStringAsFixed(2)
                                  : '—',
                              'CGPA',
                              Icons.school_outlined),
                          _metric(context, '${skills.length}', 'Skills tracked',
                              Icons.insights_outlined),
                          _metric(context, '${gaps.length}', 'Focus areas',
                              Icons.flag_outlined),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                    leading: const Icon(Icons.calendar_month_outlined),
                    title: const Text('Daily practice and skill coverage'),
                    subtitle: const Text(
                        'Compare your week with a role or saved posting.'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => PracticeScreen(uid: profile.uid)))),
                if (scoreBreakdown.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  _sectionTitle(
                      context,
                      hasBackendScore
                          ? 'Portfolio score · $backendScore/100'
                          : 'Portfolio score'),
                  const SizedBox(height: 8),
                  _panel(
                    context,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'See which parts of your profile contribute to this score.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 14),
                        ..._readinessFactors.map((factor) {
                          final earned =
                              _number(scoreBreakdown['${factor.key}_score']);
                          final maximum =
                              _number(scoreBreakdown['${factor.key}_max']);
                          if (maximum <= 0) return const SizedBox.shrink();
                          final progress = (earned / maximum).clamp(0.0, 1.0);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 13),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(factor.label,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium),
                                    ),
                                    Text(
                                      '${earned.toStringAsFixed(1)} / ${maximum.toStringAsFixed(0)}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 6,
                                    backgroundColor:
                                        AppColors.surfaceContainerHigh,
                                    color: AppColors.secondary,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        const Divider(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.info_outline,
                                size: 16, color: AppColors.secondary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Use this rubric for planning. Only recorded ratings contribute proficiency points. A new activity adds its skills without assigning a grade.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                _sectionTitle(context, 'Recorded skills'),
                const SizedBox(height: 8),
                _panel(context,
                    child: skills.isEmpty
                        ? const Text(
                            'Record a course, workshop or project to start your skill list.')
                        : Wrap(spacing: 8, runSpacing: 6, children: [
                            for (final skill in skills)
                              Chip(
                                  label: Text(skill),
                                  side: BorderSide.none,
                                  backgroundColor: AppColors.tertiaryFixed)
                          ])),
                const SizedBox(height: 18),
                _sectionTitle(context, 'Skills to build'),
                const SizedBox(height: 8),
                _panel(
                  context,
                  child: gaps.isEmpty
                      ? Row(
                          children: [
                            const Icon(Icons.check_circle_outline,
                                color: AppColors.tertiary),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Text(
                                    'Open the opportunity planner to check a specific posting.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium)),
                          ],
                        )
                      : Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: gaps
                              .take(8)
                              .map((skill) => Chip(
                                    label: Text(skill),
                                    backgroundColor: AppColors.primaryFixed
                                        .withOpacity(0.55),
                                    side: BorderSide.none,
                                    visualDensity: VisualDensity.compact,
                                  ))
                              .toList(),
                        ),
                ),
                const SizedBox(height: 18),
                _sectionTitle(context, 'Next step'),
                const SizedBox(height: 8),
                _panel(
                  context,
                  child: Row(
                    children: [
                      const Icon(Icons.trending_up, color: AppColors.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              suggestedAction ??
                                  (gaps.isNotEmpty
                                      ? 'Build evidence in ${gaps.first}'
                                      : 'Explore projects for your target role'),
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            if (nextAction is Map &&
                                nextAction['reason'] != null) ...[
                              const SizedBox(height: 4),
                              Text(nextAction['reason'].toString(),
                                  style: Theme.of(context).textTheme.bodySmall),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Explore learning resources',
                        onPressed: () => _openCareerGuidance(context),
                        icon: const Icon(Icons.arrow_forward),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          StudentExperienceScreen(studentId: profile.uid),
                    ),
                  ),
                  icon: const Icon(Icons.history),
                  label: const Text('Experience & certificate history'),
                ),
                const SizedBox(height: 10),
                StreamBuilder<List<Map<String, dynamic>>>(
                  stream: profile.uid.isEmpty
                      ? const Stream.empty()
                      : StudentActivityService().watchActivities(profile.uid),
                  builder: (context, snapshot) {
                    final activities =
                        snapshot.data ?? const <Map<String, dynamic>>[];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _sectionTitle(context, 'Activity'),
                            Text('${activities.length} recorded',
                                style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _panel(
                          context,
                          child: snapshot.hasError
                              ? Text(
                                  'Activity history is unavailable. Open Experience history to retry.',
                                  style: Theme.of(context).textTheme.bodyMedium)
                              : !snapshot.hasData
                                  ? const Center(
                                      child: CircularProgressIndicator())
                                  : activities.isEmpty
                                      ? Text(
                                          'Your courses, workshops, projects, and internships will appear here.',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium)
                                      : Column(
                                          children: activities
                                              .take(4)
                                              .map((activity) {
                                            return ListTile(
                                              contentPadding: EdgeInsets.zero,
                                              dense: true,
                                              leading: const Icon(
                                                  Icons.check_circle_outline,
                                                  color: AppColors.tertiary),
                                              title: Text(activity['title']
                                                      ?.toString() ??
                                                  'Experience'),
                                              subtitle: Text(
                                                [
                                                  activity['type'] ??
                                                      'Activity',
                                                  experienceDates(
                                                      Map<String, dynamic>.from(
                                                          activity))
                                                ]
                                                    .where((v) => v != '')
                                                    .join(' · '),
                                              ),
                                            );
                                          }).toList(),
                                        ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _openCareerGuidance(context),
                        icon: const Icon(Icons.explore_outlined),
                        label: const Text('Explore careers'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const WhatIfSimulatorScreen())),
                        icon: const Icon(Icons.tune),
                        label: const Text('Simulate'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static double _number(dynamic value) =>
      value is num ? value.toDouble() : double.tryParse(value.toString()) ?? 0;

  static Widget _panel(BuildContext context, {required Widget child}) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE8E3DC)),
        ),
        child: child,
      );

  static Widget _sectionTitle(BuildContext context, String title) => Text(
        title,
        style: Theme.of(context)
            .textTheme
            .titleMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      );

  static Widget _metric(
          BuildContext context, String value, String label, IconData icon) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: AppColors.secondary),
            const SizedBox(width: 6),
            Text(value, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(width: 5),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      );

  static void _openCareerGuidance(BuildContext context) {
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => const CareerGuidanceScreen()));
  }
}
