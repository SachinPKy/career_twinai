import '../courses/certificate_library.dart';
import '../classes/classes_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/student_provider.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../auth/login_screen.dart';
import '../courses/student_experience_screen.dart';
import 'resume_builder_screen.dart';
import 'student_profile_editor_screen.dart';
import 'student_inbox_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<StudentProvider>().profile;
    final initials = profile.name.trim().isEmpty
        ? 'ST'
        : profile.name
            .trim()
            .split(RegExp(r'\s+'))
            .take(2)
            .map((part) => part[0])
            .join()
            .toUpperCase();
    final skills = profile.skillNames;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: AppColors.primaryFixed,
                      child: Text(initials,
                          style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(profile.name,
                              style: Theme.of(context).textTheme.headlineSmall),
                          if (profile.email.isNotEmpty)
                            Text(profile.email,
                                style: Theme.of(context).textTheme.bodySmall),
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
                      icon: const Icon(Icons.edit_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const StudentProfileEditorScreen(
                                importOnOpen: true))),
                    icon: const Icon(Icons.upload_file_outlined),
                    label: const Text('Import résumé')),
                const SizedBox(height: 12),
                _panel(
                  context,
                  child: Row(
                    children: [
                      Icon(
                        profile.isProfileComplete
                            ? Icons.check_circle_outline
                            : Icons.info_outline,
                        color: profile.isProfileComplete
                            ? AppColors.tertiary
                            : AppColors.secondary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(profile.isProfileComplete
                            ? 'Your profile is ready for personalized guidance.'
                            : 'Add your academic and career details to personalize your twin.'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  const StudentProfileEditorScreen()),
                        ),
                        child: Text(
                            profile.isProfileComplete ? 'Edit' : 'Complete'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _panel(
                  context,
                  child: Wrap(
                    spacing: 24,
                    runSpacing: 16,
                    children: [
                      _fact(
                          context,
                          'CGPA',
                          profile.currentGpa > 0
                              ? profile.currentGpa.toStringAsFixed(2)
                              : '—'),
                      _fact(
                          context,
                          'Semester',
                          profile.currentSemesterNum > 0
                              ? '${profile.currentSemesterNum}'
                              : '—'),
                      _fact(
                          context,
                          'Department',
                          profile.departmentName.isEmpty
                              ? '—'
                              : profile.departmentName),
                      _fact(
                          context,
                          'Target role',
                          profile.applicantRole.isEmpty
                              ? '—'
                              : profile.applicantRole),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _panel(
                  context,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Contact and links',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 10),
                      _detail(
                          context,
                          Icons.phone_outlined,
                          profile.phoneNumber.isEmpty
                              ? 'Add phone number'
                              : profile.phoneNumber),
                      if (profile.githubUrl.isNotEmpty)
                        _detail(context, Icons.code, profile.githubUrl),
                      if (profile.linkedinUrl.isNotEmpty)
                        _detail(context, Icons.link, profile.linkedinUrl),
                      if (profile.location.isNotEmpty)
                        _detail(context, Icons.location_on_outlined,
                            profile.location),
                      if (profile.collegeName.isNotEmpty)
                        _detail(context, Icons.account_balance_outlined,
                            profile.collegeName),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _panel(
                  context,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text('Skills in your profile',
                                style: Theme.of(context).textTheme.titleMedium),
                          ),
                          Text('${skills.length}',
                              style: Theme.of(context).textTheme.labelLarge),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (skills.isEmpty)
                        Text(
                            'Skills you record from completed experiences will appear here.',
                            style: Theme.of(context).textTheme.bodySmall)
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: skills
                              .map((entry) => Chip(
                                    label: Text(entry),
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: AppColors.tertiaryFixed,
                                    side: BorderSide.none,
                                  ))
                              .toList(),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _action(context,
                    icon: Icons.lock_outline,
                    title: 'Classes',
                    subtitle: 'Create a class or join with a code',
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const ClassesScreen()))),
                const SizedBox(height: 10),
                _action(
                  context,
                  icon: Icons.mail_outline,
                  title: 'Messages',
                  subtitle: 'Read messages from your mentors',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const StudentInboxScreen()),
                  ),
                ),
                const SizedBox(height: 10),
                _action(
                  context,
                  icon: Icons.folder_open_outlined,
                  title: 'My certificates',
                  subtitle: 'View or download saved originals',
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const CertificateLibrary())),
                ),
                const SizedBox(height: 10),
                _action(
                  context,
                  icon: Icons.history,
                  title: 'Experience and certificates',
                  subtitle: 'Courses, workshops and internships by semester',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            StudentExperienceScreen(studentId: profile.uid)),
                  ),
                ),
                const SizedBox(height: 10),
                _action(
                  context,
                  icon: Icons.description_outlined,
                  title: 'Resume builder',
                  subtitle:
                      'Build a resume from your saved profile and history',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const ResumeBuilderScreen()),
                  ),
                ),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: () async {
                    await AuthService().signOut();
                    if (!context.mounted) return;
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                      (_) => false,
                    );
                  },
                  icon: const Icon(Icons.logout_outlined),
                  label: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context, {required Widget child}) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.outlineVariant.withOpacity(.4)),
        ),
        child: child,
      );

  Widget _fact(BuildContext context, String title, String value) => SizedBox(
        width: 150,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 3),
            Text(value, style: Theme.of(context).textTheme.titleSmall),
          ],
        ),
      );

  Widget _detail(BuildContext context, IconData icon, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.secondary),
            const SizedBox(width: 9),
            Expanded(child: Text(value)),
          ],
        ),
      );

  Widget _action(BuildContext context,
          {required IconData icon,
          required String title,
          required String subtitle,
          required VoidCallback onTap}) =>
      Card(
        child: ListTile(
          leading: Icon(icon, color: AppColors.primary),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      );
}
