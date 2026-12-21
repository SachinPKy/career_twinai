import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/job_role.dart';
import '../../providers/student_provider.dart';
import '../../services/opportunity_match.dart';
import '../../theme/app_theme.dart';
import '../planner/opportunity_screen.dart';
import '../simulator/what_if_simulator_screen.dart';

class CareerGuidanceScreen extends StatefulWidget {
  const CareerGuidanceScreen({super.key});
  @override
  State<CareerGuidanceScreen> createState() => _CareerGuidanceScreenState();
}

class _CareerGuidanceScreenState extends State<CareerGuidanceScreen> {
  JobRole? preview;
  bool saving = false;

  Future<void> save(StudentProvider student, JobRole role) async {
    setState(() => saving = true);
    try {
      await student.selectJobRole(role);
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Career goal updated.')));
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Could not save your goal. Check your connection and try again.')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final student = context.watch<StudentProvider>();
    final roles = student.availableJobRoles;
    final profile = student.profile;
    if (roles.isEmpty)
      return Scaffold(
          appBar: AppBar(title: const Text('Explore careers')),
          body: Center(
              child: student.roleLibraryFailed
                  ? OutlinedButton(
                      onPressed: student.loadRoleLibrary,
                      child: const Text('Retry loading roles'))
                  : const CircularProgressIndicator()));
    final role = preview ?? student.skillGapAnalysis?.targetRole ?? roles.first;
    final selected = keyOf(profile.careerPath) == keyOf(role.title);
    final match = OpportunityMatch(
        profile.toMap(), {'requiredSkills': role.requiredSkills});
    final coverage = match.requirements.isEmpty
        ? 0.0
        : match.covered / match.requirements.length;
    final theme = Theme.of(context).textTheme;
    return Scaffold(
        appBar: AppBar(title: const Text('Explore careers')),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 780),
                child: ListView(padding: const EdgeInsets.all(20), children: [
                  Text('Where do your skills fit?',
                      style: theme.headlineMedium),
                  const SizedBox(height: 8),
                  Text(profile.careerPath.trim().isEmpty
                      ? 'Compare roles before choosing a goal.'
                      : 'Your saved goal is ${profile.careerPath}. Preview another role without changing it.'),
                  const SizedBox(height: 22),
                  DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: role.id,
                      decoration: const InputDecoration(
                          labelText: 'Preview a library role'),
                      items: [
                        for (final r in roles)
                          DropdownMenuItem(
                              value: r.id,
                              child: Text(r.title,
                                  overflow: TextOverflow.ellipsis))
                      ],
                      onChanged: saving
                          ? null
                          : (id) => setState(() =>
                              preview = roles.firstWhere((r) => r.id == id))),
                  const SizedBox(height: 18),
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(role.category,
                                    style: theme.labelLarge
                                        ?.copyWith(color: AppColors.primary)),
                                const SizedBox(height: 8),
                                Text(role.description),
                                const SizedBox(height: 20),
                                Text(
                                    '${match.covered} of ${match.requirements.length} core skills listed',
                                    style: theme.titleLarge),
                                const SizedBox(height: 10),
                                LinearProgressIndicator(
                                    value: coverage,
                                    minHeight: 7,
                                    borderRadius: BorderRadius.circular(8)),
                                const SizedBox(height: 16),
                                Wrap(spacing: 8, runSpacing: 6, children: [
                                  for (final skill in match.requirements)
                                    Chip(
                                        avatar: Icon(
                                            match.missing.contains(skill)
                                                ? Icons.add_circle_outline
                                                : Icons.check_circle_outline,
                                            size: 18,
                                            color: match.missing.contains(skill)
                                                ? AppColors.primary
                                                : AppColors.tertiary),
                                        label: Text(skill))
                                ]),
                                const SizedBox(height: 12),
                                Text(match.missing.isEmpty
                                    ? 'All core skills are listed. Use the planner to link finished work.'
                                    : 'Start with ${match.missing.first}'),
                                if (match.missing.isNotEmpty)
                                  Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                          practiceTask(match.missing.first),
                                          style: theme.bodyMedium)),
                                const SizedBox(height: 18),
                                Wrap(spacing: 10, runSpacing: 8, children: [
                                  if (!selected)
                                    FilledButton(
                                        onPressed: saving
                                            ? null
                                            : () => save(student, role),
                                        child: Text(saving
                                            ? 'Saving…'
                                            : 'Make this my goal')),
                                  OutlinedButton.icon(
                                      icon: const Icon(Icons.arrow_forward,
                                          size: 18),
                                      onPressed: profile.uid.isEmpty
                                          ? null
                                          : () => Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                  builder: (_) =>
                                                      OpportunityScreen(
                                                          uid: profile.uid,
                                                          initialRoleId:
                                                              role.id))),
                                      label: const Text('Plan for this role')),
                                ]),
                              ]))),
                  if (selected) ...[
                    const SizedBox(height: 20),
                    Text('Four weeks of practice', style: theme.titleLarge),
                    const SizedBox(height: 8),
                    const Text(
                        'Use your goal and skill list to build a plan. If you configured an AI provider, it will receive these details. A local plan is available without a key.'),
                    if (student.aiRoadmapText != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: SelectableText(student.aiRoadmapText!,
                              style: const TextStyle(height: 1.55))),
                    const SizedBox(height: 12),
                    Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton(
                            onPressed: student.isLoadingAiRoadmap
                                ? null
                                : student.fetchAiRoadmap,
                            child: Text(student.isLoadingAiRoadmap
                                ? 'Preparing…'
                                : student.aiRoadmapText == null
                                    ? 'Build a plan'
                                    : 'Refresh plan'))),
                  ],
                  const Divider(height: 36),
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.tune),
                      title: const Text('Explore a what-if scenario'),
                      subtitle:
                          const Text('Explore changes to a sample profile.'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const WhatIfSimulatorScreen()))),
                ]))));
  }
}
