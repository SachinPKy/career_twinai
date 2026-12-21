import 'certificate_library.dart';
import '../../services/portfolio_service.dart';
import '../../services/opportunity_match.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../providers/student_provider.dart';
import '../../services/student_activity_service.dart';
import '../../theme/app_theme.dart';

class StudentExperienceScreen extends StatefulWidget {
  final String studentId;
  final bool openForm;
  final String? initialTitle;
  final String? initialType;
  final String? initialOrganization;
  final List<String> initialSkills;
  final int? initialSemester;

  const StudentExperienceScreen({
    super.key,
    required this.studentId,
    this.openForm = false,
    this.initialTitle,
    this.initialType,
    this.initialOrganization,
    this.initialSkills = const [],
    this.initialSemester,
  });

  @override
  State<StudentExperienceScreen> createState() =>
      _StudentExperienceScreenState();
}

class _StudentExperienceScreenState extends State<StudentExperienceScreen> {
  final _service = StudentActivityService();
  final _formKey = GlobalKey<FormState>();
  final _work = TextEditingController(), _outcome = TextEditingController();
  final _title = TextEditingController();
  final _organization = TextEditingController();
  final _duration = TextEditingController();
  final _skills = TextEditingController();
  String _type = 'INTERNSHIP';
  String _durationUnit = 'weeks';
  int _semester = 1;
  DateTime? _startDate;
  DateTime? _completionDate;
  PlatformFile? _certificate;
  bool _saving = false;
  bool _keep = true;
  String? _activityId;
  String? _formError;

  @override
  void initState() {
    super.initState();
    if (widget.openForm)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showAddRecord();
      });
    _title.text = widget.initialTitle ?? '';
    _organization.text = widget.initialOrganization ?? '';
    _skills.text = widget.initialSkills.join(', ');
    _type = _normalizedType(widget.initialType);
    _semester = widget.initialSemester?.clamp(1, 8).toInt() ?? 1;
  }

  String _normalizedType(String? value) {
    switch ((value ?? '').toUpperCase()) {
      case 'INTERNSHIP':
        return 'INTERNSHIP';
      case 'WORKSHOP':
        return 'WORKSHOP';
      case 'PROJECT':
      case 'HACKATHON':
        return 'PROJECT';
      case 'CERTIFICATION':
        return 'CERTIFICATION';
      default:
        return 'COURSE';
    }
  }

  @override
  void dispose() {
    _work.dispose();
    _outcome.dispose();
    _title.dispose();
    _organization.dispose();
    _duration.dispose();
    _skills.dispose();
    super.dispose();
  }

  String _date(DateTime? value) => value == null
      ? 'Select date'
      : '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

  Future<DateTime?> _chooseDate(DateTime? initial) async {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: initial ?? now,
      firstDate: DateTime(1990),
      lastDate: now,
    );
  }

  Future<void> _chooseCertificate() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
      withData: true,
    );
    if (result != null && result.files.isNotEmpty && mounted) {
      setState(() {
        _certificate = result.files.first;
        _activityId = null;
      });
    }
  }

  Future<void> _save(BuildContext sheetContext) async {
    if (_saving || !_formKey.currentState!.validate()) return;
    if (_completionDate == null) {
      _formError = 'Select the course or work completion date.';
      return;
    }
    if (_startDate != null && _startDate!.isAfter(_completionDate!)) {
      _formError = 'Start date must be before completion date.';
      return;
    }
    if (_certificate != null && _certificate!.bytes == null) {
      _formError =
          'The selected file could not be read. Please select it again.';
      return;
    }
    if ((_certificate?.size ?? 0) > 25 * 1024 * 1024) {
      _formError = 'Certificate files must be 25 MB or smaller.';
      return;
    }

    setState(() => _saving = true);
    try {
      final id =
          _activityId ??= DateTime.now().microsecondsSinceEpoch.toString();
      final studentProvider = context.read<StudentProvider>();
      var screeningStatus = 'NOT_PROVIDED';
      var screeningSummary =
          'Student-provided record; no certificate uploaded.';
      var verificationUrl = '';
      Map<String, dynamic>? screeningChecks;
      List<String> screeningReasons = [];

      if (_certificate case final certificate?) {
        final scan = await PortfolioService.upload('certificates', certificate,
            fields: {
              'activity': id,
              'title': _title.text.trim(),
              'keep': _keep.toString()
            });
        screeningStatus = 'SCREENED';
        screeningSummary = scan['report'] as String;
        verificationUrl = scan['link'] as String;
        screeningChecks = scan['checks'] as Map<String, dynamic>;
      }

      final earnedSkills = _skills.text
          .split(',')
          .map((skill) => skill.trim())
          .where((skill) => skill.isNotEmpty)
          .toSet()
          .toList();
      await _service.saveActivity(
        studentId: widget.studentId,
        activity: {
          'id': id,
          'title': _title.text.trim(),
          'outcome': _outcome.text.trim(),
          'workUrl': _work.text.trim(),
          'type': _type,
          'organization': _organization.text.trim(),
          'semester': _semester,
          'duration': double.parse(_duration.text.trim()),
          'durationUnit': _durationUnit,
          'startDate': _startDate?.toIso8601String().substring(0, 10),
          'completionDate': _completionDate!.toIso8601String().substring(0, 10),
          'skillsEarned': earnedSkills,
          'certificateFileName': _certificate?.name,
          'certificateScreened': _certificate != null,
          'certificateStatus': screeningStatus,
          'certificateSummary': screeningSummary,
          'verificationUrl': verificationUrl,
          'certificateChecks': screeningChecks,
          'certificateReasons': screeningReasons,
          'createdAt': FieldValue.serverTimestamp(),
        },
      );
      await studentProvider.loadStudentProfile(widget.studentId);

      if (!mounted) return;
      _work.clear();
      _outcome.clear();
      _title.clear();
      _organization.clear();
      _duration.clear();
      _skills.clear();
      setState(() {
        _certificate = null;
        _activityId = null;
        _startDate = null;
        _completionDate = null;
        _saving = false;
      });
      if (sheetContext.mounted) Navigator.pop(sheetContext);
      _message(screeningStatus == 'SCREENED'
          ? screeningSummary
          : 'Record saved. Earned skills are now part of your twin.');
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        _formError = error is StateError
            ? error.message
            : 'Could not save your activity. Check your connection and try again.';
        if (_keep && _certificate != null) {
          _formError =
              '$_formError Check My certificates for any copy already saved.';
        }
        if (!sheetContext.mounted) _message(_formError!);
      }
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<StudentProvider>().profile;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Experience & certificates'),
        backgroundColor: AppColors.surface,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Keep every semester’s learning and work history in one place. Automated checks can flag inconsistencies, but only the issuing organization can confirm authenticity.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const CertificateLibrary())),
                  icon: const Icon(Icons.folder_open_outlined),
                  label: const Text('My certificates')),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _saving ? null : _showAddRecord,
                icon: const Icon(Icons.add),
                label: const Text('Add completed work'),
              ),
              const SizedBox(height: 22),
              Text('Your history',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 10),
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: _service.watchActivities(widget.studentId),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _emptyState(
                        'History could not be loaded. Check your connection and try again.');
                  }
                  if (!snapshot.hasData) {
                    return const Padding(
                      padding: EdgeInsets.all(30),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final records = snapshot.data!;
                  if (records.isEmpty) {
                    return _emptyState(
                        '${profile.displayName}, your courses, workshops, projects and internships will appear here when you add them.');
                  }
                  return Column(
                    children: records.map(_activityCard).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState(String text) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.outlineVariant.withOpacity(.4)),
        ),
        child: Row(
          children: [
            const Icon(Icons.history, color: AppColors.secondary),
            const SizedBox(width: 12),
            Expanded(child: Text(text)),
          ],
        ),
      );

  Widget _activityCard(Map<String, dynamic> record) {
    final skills = (record['skillsEarned'] as List<dynamic>? ?? [])
        .map((skill) => skill.toString())
        .toList();
    final completion =
        DateTime.tryParse(record['completionDate']?.toString() ?? '');
    final dateText = completion == null
        ? 'Date not set'
        : '${completion.day.toString().padLeft(2, '0')}/${completion.month.toString().padLeft(2, '0')}/${completion.year}';
    final hasCertificate = record['certificateScreened'] == true ||
        (record['certificateFileName']?.toString() ?? '').isNotEmpty;
    final status = record['certificateStatus']?.toString() ?? 'NOT_PROVIDED';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outlineVariant.withOpacity(.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: AppColors.primaryFixed,
                child: Icon(_iconFor(record['type']?.toString() ?? ''),
                    color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(record['title']?.toString() ?? 'Activity',
                        style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      [
                        record['type'] ?? 'ACTIVITY',
                        if (record['semester'] != null)
                          'Semester ${record['semester']}',
                        if (record['source'] == 'resume') 'From résumé'
                      ].join(' · '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if ((record['organization']?.toString() ?? '').isNotEmpty)
                      Text(record['organization'].toString(),
                          style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              if (completion != null)
                Text(dateText, style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              if (record['duration'] != null)
                _meta(Icons.schedule,
                    '${record['duration'] ?? '—'} ${record['durationUnit'] ?? ''}'),
              if (completion != null)
                _meta(Icons.event_available_outlined, 'Completed $dateText')
              else if ((record['dateLabel'] ?? '') != '')
                _meta(Icons.calendar_month_outlined, record['dateLabel']),
              _meta(
                  Icons.verified_outlined,
                  hasCertificate
                      ? _statusLabel(status)
                      : record['source'] == 'resume'
                          ? 'Self-reported'
                          : 'No certificate'),
            ],
          ),
          if (skills.isNotEmpty) ...[
            const SizedBox(height: 11),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: skills
                  .map((skill) => Chip(
                        label: Text(skill),
                        visualDensity: VisualDensity.compact,
                        backgroundColor: AppColors.tertiaryFixed,
                        side: BorderSide.none,
                      ))
                  .toList(),
            ),
          ],
          if ((record['outcome'] ?? '').toString().isNotEmpty)
            Text(record['outcome'].toString()),
          if (postingLink(record['workUrl']) != null)
            TextButton.icon(
                icon: const Icon(Icons.open_in_new),
                label: const Text('View work'),
                onPressed: () => launchUrl(postingLink(record['workUrl'])!,
                    mode: LaunchMode.externalApplication)),
          if (hasCertificate) ...[
            const Divider(height: 22),
            Text(record['certificateSummary']?.toString() ?? '',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                if (postingLink(record['verificationUrl']) case final link?)
                  TextButton.icon(
                    onPressed: () => launchUrl(
                      link,
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.open_in_new),
                    label: Text('Open ${link.host}'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _meta(IconData icon, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.secondary),
          const SizedBox(width: 5),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      );

  String _statusLabel(String status) {
    switch (status) {
      case 'VERIFIED':
        return 'Issuer check recorded';
      case 'FLAGGED':
      case 'SCREENED':
        return 'Check with issuer';
      case 'REJECTED':
        return 'Details did not match';
      default:
        return 'Screening unavailable';
    }
  }

  IconData _iconFor(String type) {
    switch (type) {
      case 'INTERNSHIP':
        return Icons.work_outline;
      case 'WORKSHOP':
        return Icons.groups_outlined;
      case 'PROJECT':
        return Icons.code;
      default:
        return Icons.school_outlined;
    }
  }

  Future<void> _showAddRecord() async {
    _formError = null;
    final profile = context.read<StudentProvider>().profile;
    if (widget.initialSemester == null) {
      _semester = profile.currentSemesterNum.clamp(1, 8).toInt();
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
              20, 16, 20, MediaQuery.viewInsetsOf(context).bottom + 16),
          child: AbsorbPointer(
              absorbing: _saving,
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Add experience',
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        value: _type,
                        decoration: const InputDecoration(labelText: 'Type'),
                        items: const [
                          DropdownMenuItem(
                              value: 'INTERNSHIP', child: Text('Internship')),
                          DropdownMenuItem(
                              value: 'COURSE', child: Text('Course')),
                          DropdownMenuItem(
                              value: 'WORKSHOP', child: Text('Workshop')),
                          DropdownMenuItem(
                              value: 'PROJECT', child: Text('Project')),
                          DropdownMenuItem(
                              value: 'CERTIFICATION',
                              child: Text('Certification')),
                        ],
                        onChanged: (value) =>
                            setSheetState(() => _type = value ?? _type),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _title,
                        decoration: const InputDecoration(labelText: 'Title'),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                                ? 'Enter a title'
                                : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _organization,
                        decoration: const InputDecoration(
                            labelText: 'Organization / provider'),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<int>(
                        value: _semester,
                        decoration:
                            const InputDecoration(labelText: 'Semester'),
                        items: List.generate(
                            8,
                            (i) => DropdownMenuItem(
                                value: i + 1,
                                child: Text('Semester ${i + 1}'))),
                        onChanged: (value) =>
                            setSheetState(() => _semester = value ?? 1),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _duration,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: const InputDecoration(
                                  labelText: 'Duration', hintText: 'e.g. 2'),
                              validator: (value) =>
                                  !(double.tryParse(value ?? '')?.isFinite ??
                                              false) ||
                                          (double.tryParse(value ?? '') ?? 0) <=
                                              0
                                      ? 'Enter duration'
                                      : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _durationUnit,
                              decoration:
                                  const InputDecoration(labelText: 'Unit'),
                              items: const [
                                DropdownMenuItem(
                                    value: 'days', child: Text('Days')),
                                DropdownMenuItem(
                                    value: 'weeks', child: Text('Weeks')),
                                DropdownMenuItem(
                                    value: 'months', child: Text('Months')),
                                DropdownMenuItem(
                                    value: 'hours', child: Text('Hours')),
                              ],
                              onChanged: (value) => setSheetState(
                                  () => _durationUnit = value ?? 'weeks'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final value = await _chooseDate(_startDate);
                                if (value != null) {
                                  setSheetState(() => _startDate = value);
                                }
                              },
                              icon: const Icon(Icons.event),
                              label: Text('Start: ${_date(_startDate)}'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final value =
                                    await _chooseDate(_completionDate);
                                if (value != null) {
                                  setSheetState(() => _completionDate = value);
                                }
                              },
                              icon: const Icon(Icons.event_available),
                              label:
                                  Text('Completed: ${_date(_completionDate)}'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _skills,
                        decoration: const InputDecoration(
                          helperMaxLines: 2,
                          labelText: 'Skills earned',
                          hintText: 'Python, teamwork, data analysis',
                          helperText:
                              'Separate skills with commas; they are added to your Career Twin.',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                          controller: _outcome,
                          maxLength: 300,
                          maxLines: 2,
                          decoration: const InputDecoration(
                              labelText: 'What did you accomplish?',
                              hintText:
                                  'Describe your contribution and one result.')),
                      TextFormField(
                          controller: _work,
                          keyboardType: TextInputType.url,
                          decoration: const InputDecoration(
                              labelText: 'Project or portfolio URL (optional)',
                              hintText: 'https://…'),
                          validator: (v) =>
                              (v ?? '').trim().isEmpty || postingLink(v) != null
                                  ? null
                                  : 'Use a full https:// link'),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _saving
                            ? null
                            : () async {
                                await _chooseCertificate();
                                if (context.mounted) setSheetState(() {});
                              },
                        icon: const Icon(Icons.qr_code_scanner),
                        label: Text(_certificate?.name ??
                            'Scan a certificate · PDF or image'),
                      ),
                      const SizedBox(height: 4),
                      if (_certificate != null) ...[
                        SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Keep a private copy'),
                            subtitle: const Text(
                                'Save the original to My certificates on the CareerTwin server.'),
                            value: _keep,
                            onChanged: _saving
                                ? null
                                : (value) =>
                                    setSheetState(() => _keep = value)),
                        const Text(
                            'Saving scans the file and checks supported Coursera, Credly and NPTEL links. Only the issuer can confirm authenticity.'),
                        TextButton(
                            onPressed: _saving
                                ? null
                                : () => setSheetState(() {
                                      _certificate = null;
                                      _activityId = null;
                                    }),
                            child: const Text('Remove attachment')),
                      ],
                      const SizedBox(height: 14),
                      if (_formError != null)
                        Text(_formError!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving
                              ? null
                              : () async {
                                  _formError = null;
                                  final future = _save(context);
                                  setSheetState(() {});
                                  await future;
                                  if (context.mounted) setSheetState(() {});
                                },
                          child: _saving
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Save to my history'),
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        ),
      ),
    );
  }
}
