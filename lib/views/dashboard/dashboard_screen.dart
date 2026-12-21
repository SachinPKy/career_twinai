import '../profile/student_profile_editor_screen.dart';
import '../courses/reminders.dart';
import 'skill_progress.dart';
import '../practice/practice_screen.dart';
import '../planner/opportunity_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/student_profile.dart';
import '../../theme/app_theme.dart';
import '../../providers/student_provider.dart';
import '../profile/resume_builder_screen.dart';
import '../simulator/what_if_simulator_screen.dart';
import '../courses/student_experience_screen.dart';
import '../../services/student_activity_service.dart';
import 'academic_setup_dialog.dart';
import 'daily_schedule_widget.dart';

class DashboardScreen extends StatefulWidget {
  final Function(int)? onNavigateTab;
  const DashboardScreen({super.key, this.onNavigateTab});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with AutomaticKeepAliveClientMixin {
  // Keep the reminder timer and practice history alive while browsing other tabs.
  @override
  bool get wantKeepAlive => true;
  final StudentActivityService _activityService = StudentActivityService();
  Stream<List<Map<String, dynamic>>>? _activityStream;
  String _activityStreamStudentId = '';

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final studentProvider = context.watch<StudentProvider>();
    final profile = studentProvider.profile;
    final twin = studentProvider.backendDigitalTwin;
    final backendReadiness = twin?['career_readiness'];
    final localReadiness =
        studentProvider.skillGapAnalysis?.readinessPercentage;
    final hasReadiness = backendReadiness is num || localReadiness != null;
    final score = ((backendReadiness is num
            ? backendReadiness.toInt()
            : localReadiness?.round() ?? 0))
        .clamp(0, 100);
    final category = twin?['readiness_category']?.toString() ??
        (localReadiness != null
            ? 'Role skill match'
            : 'Add skills to calculate');
    final targetRole = profile.careerPath.trim().isEmpty
        ? 'Choose a career goal'
        : profile.careerPath;
    final nextAction = twin?['next_best_action'];
    final actionTitle = nextAction is Map
        ? nextAction['title']?.toString() ?? 'Review your career roadmap'
        : 'Review your career roadmap';
    final actionReason =
        nextAction is Map ? nextAction['reason']?.toString() ?? '' : '';
    final breakdown = twin?['score_breakdown'];
    final firstName = profile.name.trim().split(RegExp(r'\s+')).first;
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 17
            ? 'Good afternoon'
            : 'Good evening';
    final activityStream = _activitiesFor(profile.uid);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 650),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, child) => Opacity(
                      opacity: value,
                      child: Transform.translate(
                        offset: Offset(0, 12 * (1 - value)),
                        child: child,
                      ),
                    ),
                    child: _buildWelcomePanel(
                      context,
                      greeting: greeting,
                      firstName: firstName,
                      profile: profile,
                      targetRole: targetRole,
                    ),
                  ),
                  if (profile.uid.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    if (!profile.isProfileComplete) ...[
                      Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                              color: const Color(0xffe0f0e7),
                              borderRadius: BorderRadius.circular(20)),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Start with your résumé',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.tertiary)),
                                const SizedBox(height: 6),
                                const Text(
                                    'Check your contact details, skills and experience before adding them to your profile.'),
                                const SizedBox(height: 10),
                                Wrap(spacing: 8, runSpacing: 6, children: [
                                  FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                          backgroundColor: AppColors.tertiary),
                                      onPressed: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                              builder: (_) =>
                                                  const StudentProfileEditorScreen(
                                                      importOnOpen: true))),
                                      icon: const Icon(
                                          Icons.upload_file_outlined,
                                          size: 19),
                                      label: const Text('Import résumé')),
                                  TextButton(
                                      onPressed: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                              builder: (_) =>
                                                  const StudentProfileEditorScreen())),
                                      child: const Text('Enter manually'))
                                ])
                              ])),
                      const SizedBox(height: 12)
                    ],
                    SkillProgress(uid: profile.uid, key: ValueKey(profile.uid)),
                    StudyReminders(profile.uid,
                        key: ValueKey('reminders-${profile.uid}')),
                  ],
                  const SizedBox(height: 12),
                  Card(
                      child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          leading: const CircleAvatar(
                              backgroundColor: Color(0xffdbeee3),
                              child: Icon(Icons.add_task,
                                  color: AppColors.tertiary)),
                          title: const Text('Daily check-in',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: const Text(
                              'Log a skill, review your week and choose your next exercise.'),
                          onTap: profile.uid.isEmpty
                              ? null
                              : () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          PracticeScreen(uid: profile.uid))),
                          trailing: const Icon(Icons.arrow_forward))),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 12),
                          ),
                          onPressed: profile.uid.isEmpty
                              ? null
                              : () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => StudentExperienceScreen(
                                        studentId: profile.uid,
                                        openForm: true,
                                      ),
                                    ),
                                  ),
                          icon: const Icon(Icons.add_circle_outline, size: 18),
                          label: const Text(
                            'Add experience',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 12),
                          ),
                          onPressed: () => widget.onNavigateTab?.call(3),
                          icon: const Icon(Icons.forum_outlined, size: 18),
                          label: const Text(
                            'Ask advisor',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Card(
                      child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                          leading: const CircleAvatar(
                              backgroundColor: Color(0xffdbeee3),
                              child: Icon(Icons.work_outline,
                                  color: AppColors.tertiary)),
                          title: const Text('Opportunity planner',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: const Text(
                              'Compare job requirements, link work and track applications.'),
                          trailing: const Icon(Icons.arrow_forward),
                          onTap: profile.uid.isEmpty
                              ? null
                              : () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => OpportunityScreen(
                                          uid: profile.uid))))),
                  const SizedBox(height: 18),
                  _sectionLabel(
                      context,
                      backendReadiness is num
                          ? 'Portfolio score'
                          : 'Role coverage'),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: AppColors.outlineVariant.withOpacity(0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 76,
                              height: 76,
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(
                                    begin: 0,
                                    end: hasReadiness ? score / 100 : 0),
                                duration: const Duration(milliseconds: 1000),
                                curve: Curves.easeOutCubic,
                                builder: (context, progress, _) => Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    CircularProgressIndicator(
                                      value: progress,
                                      strokeWidth: 7,
                                      strokeCap: StrokeCap.round,
                                      backgroundColor:
                                          AppColors.surfaceContainerHigh,
                                      color: AppColors.primary,
                                    ),
                                    Center(
                                      child: Text(
                                        hasReadiness ? '$score' : '—',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(category,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium),
                                  const SizedBox(height: 4),
                                  Text(
                                      backendReadiness is num
                                          ? 'Academics, ratings and experience across all roles'
                                          : localReadiness != null
                                              ? 'Estimated role skill match'
                                              : 'Add skills to calculate',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (breakdown is Map)
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: const Text('How is this calculated?'),
                            children: [
                              for (final metric in const {
                                'academic': 'CGPA',
                                'technical_skills': 'Skill self-ratings',
                                'moocs': 'Courses and certificates',
                                'projects': 'Projects and hackathons',
                                'internships': 'Internships',
                                'workshops': 'Workshops',
                                'placement_prep': 'Interview preparation'
                              }.entries)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(children: [
                                    Expanded(child: Text(metric.value)),
                                    Text(
                                        "${breakdown['${metric.key}_score'] ?? 0} / ${breakdown['${metric.key}_max'] ?? 0}"),
                                  ]),
                                ),
                              const Text(
                                  'Missing information earns no points. Practice minutes track effort separately from your ratings.'),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  _sectionLabel(context, 'Recommended next step'),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppColors.primaryFixed.withOpacity(0.42),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.trending_up,
                            color: AppColors.primary, size: 22),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(actionTitle,
                                  style:
                                      Theme.of(context).textTheme.titleSmall),
                              if (actionReason.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(actionReason,
                                    style:
                                        Theme.of(context).textTheme.bodySmall),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Explore career path',
                          onPressed: () => widget.onNavigateTab?.call(2),
                          icon: const Icon(Icons.arrow_forward),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Material(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const WhatIfSimulatorScreen())),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 17),
                        child: Row(
                          children: [
                            const Icon(Icons.tune,
                                color: Colors.white, size: 22),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: const [
                                  Text('Explore career scenarios',
                                      style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15)),
                                  SizedBox(height: 3),
                                  Text(
                                      'Explore a sample profile and compare different skill levels.',
                                      style: TextStyle(
                                          color: Colors.white70, fontSize: 12)),
                                ],
                              ),
                            ),
                            const Icon(Icons.arrow_forward,
                                color: Colors.white70, size: 19),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const DailyScheduleWidget(),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _sectionLabel(context, 'Recent activity'),
                      TextButton(
                        onPressed: () => widget.onNavigateTab?.call(1),
                        child: const Text('Explore learning'),
                      ),
                    ],
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                          color: AppColors.outlineVariant.withOpacity(0.4)),
                    ),
                    child: profile.uid.isEmpty
                        ? Text(
                            'Your completed courses, projects, and internships will appear here.',
                            style: Theme.of(context).textTheme.bodySmall,
                          )
                        : StreamBuilder<List<Map<String, dynamic>>>(
                            stream: activityStream,
                            builder: (context, snapshot) {
                              if (snapshot.hasError) {
                                return Text(
                                  'Activity history is temporarily unavailable.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                );
                              }
                              final recentActivities = snapshot.data ??
                                  const <Map<String, dynamic>>[];
                              if (!snapshot.hasData) {
                                return const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 6),
                                  child: LinearProgressIndicator(minHeight: 2),
                                );
                              }
                              if (recentActivities.isEmpty) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Your completed courses, projects, and internships will appear here.',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 8),
                                    TextButton.icon(
                                      onPressed: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              StudentExperienceScreen(
                                                  studentId: profile.uid),
                                        ),
                                      ),
                                      icon: const Icon(Icons.add, size: 18),
                                      label: const Text(
                                          'Record your first activity'),
                                    ),
                                  ],
                                );
                              }
                              return Column(
                                children:
                                    recentActivities.take(3).map((activity) {
                                  final type = (activity['type'] ?? 'ACTIVITY')
                                      .toString();
                                  final date = (activity['completionDate'] ??
                                                  '') ==
                                              '' &&
                                          (activity['dateLabel'] ?? '') != ''
                                      ? activity['dateLabel'] as String
                                      : _formatActivityDate(
                                          (activity['completionDate'] ??
                                                  activity['date'])
                                              ?.toString());
                                  return Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 7),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 18,
                                          backgroundColor:
                                              AppColors.secondaryFixed,
                                          child: Icon(_activityIcon(type),
                                              size: 17,
                                              color: AppColors.secondary),
                                        ),
                                        const SizedBox(width: 11),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                  activity['title']
                                                          ?.toString() ??
                                                      'Completed activity',
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleSmall),
                                              const SizedBox(height: 2),
                                              Text(
                                                  '$type${activity['semester'] == null ? '' : ' · Semester ${activity['semester']}'}${date.isEmpty ? '' : ' · $date'}',
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall),
                                            ],
                                          ),
                                        ),
                                        const Icon(Icons.check_circle,
                                            size: 18,
                                            color: AppColors.tertiary),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                          color: AppColors.outlineVariant.withOpacity(0.4)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.description_outlined,
                            color: AppColors.secondary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Resume builder',
                                  style:
                                      Theme.of(context).textTheme.titleSmall),
                              const SizedBox(height: 3),
                              Text('Create a polished, ATS-friendly resume.',
                                  style: Theme.of(context).textTheme.bodySmall),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const ResumeBuilderScreen())),
                          child: const Text('Open'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Stream<List<Map<String, dynamic>>>? _activitiesFor(String studentId) {
    if (studentId != _activityStreamStudentId) {
      _activityStreamStudentId = studentId;
      _activityStream = studentId.isEmpty
          ? null
          : _activityService.watchActivities(studentId);
    }
    return _activityStream;
  }

  Widget _buildWelcomePanel(
    BuildContext context, {
    required String greeting,
    required String firstName,
    required StudentProfile profile,
    required String targetRole,
  }) {
    final role = profile.careerPath.trim();
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppColors.primary, Color(0xFF762F1D)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withOpacity(0.18),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              top: -48,
              right: -24,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.055),
                ),
              ),
            ),
            Positioned(
              top: 15,
              right: 28,
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withOpacity(0.10)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$greeting, $firstName',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit academic profile',
                        onPressed: () => AcademicSetupDialog.show(context),
                        icon:
                            const Icon(Icons.tune_rounded, color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    profile.departmentName.isEmpty
                        ? 'Your career workspace'
                        : '${profile.department}  ·  ${profile.semester}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.white.withOpacity(0.82),
                        ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _welcomeTag(
                        icon: Icons.track_changes_rounded,
                        label: role.isEmpty ? targetRole : role,
                      ),
                      _welcomeTag(
                        icon: Icons.school_rounded,
                        label: profile.cgpa > 0
                            ? 'CGPA ${profile.cgpa.toStringAsFixed(2)}'
                            : 'Add your CGPA',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _welcomeTag({required IconData icon, required String label}) =>
      Container(
        constraints: const BoxConstraints(maxWidth: 245),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.13),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: Colors.white.withOpacity(0.16)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: Colors.white),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _sectionLabel(BuildContext context, String label) => Text(
        label,
        style: Theme.of(context)
            .textTheme
            .titleMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      );

  IconData _activityIcon(String type) {
    switch (type.toUpperCase()) {
      case 'PROJECT':
        return Icons.code;
      case 'INTERNSHIP':
        return Icons.work_outline;
      case 'CERTIFICATION':
      case 'MOOC':
      case 'COURSE':
        return Icons.school_outlined;
      case 'WORKSHOP':
        return Icons.handyman_outlined;
      case 'HACKATHON':
        return Icons.lightbulb_outline;
      default:
        return Icons.task_alt;
    }
  }

  String _formatActivityDate(String? value) {
    final date = value == null ? null : DateTime.tryParse(value);
    if (date == null) return '';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }
}
