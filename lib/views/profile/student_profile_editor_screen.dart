import 'resume_review.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../../services/portfolio_service.dart';
import 'package:provider/provider.dart';

import '../../providers/student_provider.dart';
import '../../theme/app_theme.dart';
import '../../services/opportunity_match.dart' show unique, RecordMap;

class StudentProfileEditorScreen extends StatefulWidget {
  final bool importOnOpen;
  const StudentProfileEditorScreen({super.key, this.importOnOpen = false});

  @override
  State<StudentProfileEditorScreen> createState() =>
      _StudentProfileEditorScreenState();
}

class _StudentProfileEditorScreenState
    extends State<StudentProfileEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _department = TextEditingController();
  final _college = TextEditingController();
  final _batch = TextEditingController();
  final _role = TextEditingController();
  final _skills = TextEditingController();
  final _levels = <String, int>{};
  List<String> get skillNames =>
      unique(_skills.text.split(',').map((s) => s.trim()));
  final _github = TextEditingController();
  final _linkedin = TextEditingController();
  final _location = TextEditingController();
  final _cgpa = TextEditingController();
  int _semester = 1;
  bool _saving = false;
  bool _reading = false;
  String? _importNote;

  RecordMap? _resume;
  RecordMap _scan = {};
  bool _loaded = false;
  Map<String, TextEditingController> get _fields => {
        'name': _name,
        'phone': _phone,
        'college': _college,
        'department': _department,
        'batch': _batch,
        'cgpa': _cgpa,
        'github': _github,
        'linkedin': _linkedin,
        'location': _location,
        'role': _role
      };
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.importOnOpen) _importResume();
    });
  }

  Future<void> _review(RecordMap scan) async {
    final previous = _resume ?? await PortfolioService.resumeProfile();
    if (!mounted) return;
    final result = await Navigator.push<RecordMap>(
        context,
        MaterialPageRoute(
            builder: (_) => ResumeReview(
                    saved: previous,
                    scan: scan,
                    skills: skillNames,
                    current: {
                      for (final item in _fields.entries)
                        item.key: item.value.text.trim(),
                      'semester': _semester == 1 && _department.text.isEmpty
                          ? ''
                          : '$_semester'
                    })));
    if (result == null || !mounted) return;
    final fields = result['fields'] as Map;
    for (final item in _fields.entries) {
      item.value.text = fields[item.key] ?? '';
    }
    _semester = int.tryParse(fields['semester'] ?? '') ?? _semester;
    _skills.text = (result['skills'] as List).join(', ');
    _resume = result['resume'];
    _loaded = true;
    _scan = {'text': scan['text'] ?? ''};
    _importNote =
        '${(_resume!["entries"] as List).length} experiences ready. Save your profile to update your history and résumé.';
  }

  Future<void> _manage() async {
    setState(() => _reading = true);
    try {
      await _review(_scan);
    } catch (_) {
      _importNote = 'Could not open saved résumé details. Try again.';
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<void> _importResume() async {
    setState(() {
      _reading = true;
      _importNote = null;
    });
    try {
      final selection = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['pdf', 'docx', 'txt', 'jpg', 'jpeg', 'png'],
          withData: true);
      if (selection == null) return;
      final file = selection.files.single;
      if (file.size > 6 * 1024 * 1024)
        throw StateError('Choose a résumé up to 6 MB.');
      final data = await PortfolioService.upload('resume', file);
      await _review(data);
    } on StateError catch (error) {
      _importNote = error.message;
    } catch (_) {
      _importNote =
          'Could not read this résumé. Check your connection or fill in the fields below.';
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final profile = context.read<StudentProvider>().profile;
    _name.text = profile.displayName;
    _phone.text = profile.phoneNumber;
    _department.text = profile.departmentName;
    _college.text = profile.collegeName;
    _batch.text = profile.batchName;
    _role.text = profile.careerPath.isNotEmpty
        ? profile.careerPath
        : profile.applicantRole;
    _skills.text = profile.skillNames.join(', ');
    _levels.addAll(profile.skillProficiencies);
    _github.text = profile.githubUrl;
    _linkedin.text = profile.linkedinUrl;
    _location.text = profile.location;
    _cgpa.text = profile.currentGpa > 0 ? profile.currentGpa.toString() : '';
    _semester = profile.currentSemesterNum.clamp(1, 8);
    _initialized = true;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _department.dispose();
    _college.dispose();
    _batch.dispose();
    _role.dispose();
    _skills.dispose();
    _github.dispose();
    _linkedin.dispose();
    _location.dispose();
    _cgpa.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_role.text.trim().isEmpty && !_loaded) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Choose a target role.')));
      return;
    }
    setState(() => _saving = true);
    try {
      final skipped =
          await context.read<StudentProvider>().updateStudentDetails(
                resume: _resume,
                displayName: _name.text.trim(),
                phoneNumber: _phone.text.trim(),
                departmentName: _department.text.trim(),
                collegeName: _college.text.trim(),
                batchName: _batch.text.trim(),
                applicantRole: _role.text.trim(),
                githubUrl: _github.text.trim(),
                linkedinUrl: _linkedin.text.trim(),
                location: _location.text.trim(),
                listedSkills: skillNames,
                skillProficiencies: {
                  for (final name in skillNames)
                    if ((_levels[name] ?? 0) > 0) name: _levels[name]!
                },
                currentGpa: double.tryParse(_cgpa.text.trim()) ?? 0,
                semester: _semester,
              );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(skipped > 0
                ? 'Profile saved. $skipped existing entries kept.'
                : _loaded
                    ? 'Profile, history and résumé saved.'
                    : 'Profile saved.')));
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(error is StateError
                  ? error.message
                  : 'Save could not be confirmed. Check your connection and reopen the profile before retrying.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? value) => value == null || value.trim().isEmpty
      ? 'Required to complete your profile'
      : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Your profile'), actions: [
        TextButton(
            onPressed: _saving || _reading ? null : _save,
            child: const Text('Save'))
      ]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 650),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton.icon(
                        onPressed: _saving || _reading ? null : _importResume,
                        icon: const Icon(Icons.upload_file_outlined),
                        label: Text(
                            _reading ? 'Reading résumé…' : 'Import résumé')),
                    const SizedBox(height: 8),
                    Text(
                        _importNote ??
                            'PDF, Word (.docx), TXT, PNG or JPEG up to 6 MB. Review the scan before saving. The original file is discarded.',
                        style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 22),
                    OutlinedButton.icon(
                        onPressed: _reading || _saving ? null : _manage,
                        icon: const Icon(Icons.fact_check_outlined),
                        label: Text(_loaded
                            ? 'Review imported details'
                            : 'Edit saved résumé details')),
                    const SizedBox(height: 18),
                    Text('Your information',
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 6),
                    Text(
                      'These details are saved to your account and used to personalize your career twin and resume.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 18),
                    TextFormField(
                        controller: _name,
                        decoration:
                            const InputDecoration(labelText: 'Full name'),
                        validator: _required),
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                            labelText: 'Phone number (optional)')),
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: _college,
                        decoration: const InputDecoration(labelText: 'College'),
                        validator: _loaded ? null : _required),
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: _department,
                        decoration: const InputDecoration(
                            labelText: 'Department / degree'),
                        validator: _loaded ? null : _required),
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: _batch,
                        decoration: const InputDecoration(
                            labelText: 'Batch (e.g. 2023–2027)'),
                        validator: _loaded ? null : _required),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _cgpa,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                          labelText: 'Current CGPA (optional)'),
                      validator: (value) {
                        if ((value ?? '').trim().isEmpty) return null;
                        final number = double.tryParse(value ?? '');
                        return number == null ||
                                !number.isFinite ||
                                number <= 0 ||
                                number > 10
                            ? 'Enter a CGPA between 0 and 10'
                            : null;
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      key: ValueKey(_semester),
                      value: _semester,
                      decoration:
                          const InputDecoration(labelText: 'Current semester'),
                      items: List.generate(
                          8,
                          (index) => DropdownMenuItem(
                              value: index + 1,
                              child: Text('Semester ${index + 1}'))),
                      onChanged: (value) =>
                          setState(() => _semester = value ?? 1),
                    ),
                    const SizedBox(height: 12),
                    DropdownMenu<String>(
                        controller: _role,
                        expandedInsets: EdgeInsets.zero,
                        label: const Text('Target role'),
                        enableFilter: true,
                        requestFocusOnTap: true,
                        dropdownMenuEntries: [
                          for (final role in context
                              .watch<StudentProvider>()
                              .availableJobRoles)
                            DropdownMenuEntry(
                                value: role.title, label: role.title)
                        ]),
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: _skills,
                        minLines: 1,
                        maxLines: 4,
                        decoration: const InputDecoration(
                            labelText: 'Skills, separated by commas',
                            hintText: 'Python, SQL, Git'),
                        onChanged: (_) => setState(() {})),
                    Wrap(spacing: 6, runSpacing: 2, children: [
                      for (final name in unique([
                        ...skillNames,
                        ...?context
                            .watch<StudentProvider>()
                            .skillGapAnalysis
                            ?.missingSkills,
                        'Python',
                        'Git',
                        'SQL',
                        'Power BI',
                        'Java',
                        'Docker',
                        'Excel'
                      ]).take(skillNames.length + 7))
                        FilterChip(
                            label: Text(name),
                            selected: skillNames.contains(name),
                            onSelected: (value) => setState(() {
                                  final changed = [...skillNames];
                                  if (value) {
                                    changed.add(name);
                                  } else {
                                    changed.remove(name);
                                    _levels.remove(name);
                                  }
                                  _skills.text = changed.join(', ');
                                })),
                    ]),
                    if (skillNames.isNotEmpty)
                      ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: const Text('Rate your skills (optional)'),
                          subtitle: const Text(
                              'Self-ratings inform the planning score. Leave a skill unrated if unsure.'),
                          children: [
                            for (final name in skillNames)
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: DropdownButtonFormField<int>(
                                    key: ValueKey(name),
                                    isExpanded: true,
                                    value: (_levels[name] ?? 0) > 5
                                        ? ((_levels[name] ?? 0) / 20)
                                            .round()
                                            .clamp(1, 5)
                                        : (_levels[name] ?? 0).clamp(0, 5),
                                    decoration:
                                        InputDecoration(labelText: name),
                                    items: const [
                                      DropdownMenuItem(
                                          value: 0, child: Text('Unrated')),
                                      DropdownMenuItem(
                                          value: 1,
                                          child: Text(
                                              '1 / 5 · I know the basics')),
                                      DropdownMenuItem(
                                          value: 2,
                                          child: Text(
                                              '2 / 5 · I can follow a guide')),
                                      DropdownMenuItem(
                                          value: 3,
                                          child: Text(
                                              '3 / 5 · I work independently')),
                                      DropdownMenuItem(
                                          value: 4,
                                          child: Text(
                                              '4 / 5 · I solve unfamiliar tasks')),
                                      DropdownMenuItem(
                                          value: 5,
                                          child: Text(
                                              '5 / 5 · I can mentor others')),
                                    ],
                                    onChanged: (value) => setState(
                                        () => _levels[name] = value ?? 0),
                                  )),
                          ]),
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: _github,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                            labelText: 'GitHub profile URL (optional)')),
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: _linkedin,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                            labelText: 'LinkedIn profile URL (optional)')),
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: _location,
                        decoration: const InputDecoration(
                            labelText: 'Location (optional)')),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _saving || _reading ? null : _save,
                      child: _saving
                          ? const CircularProgressIndicator()
                          : Text(_loaded
                              ? 'Save profile and history'
                              : 'Save profile'),
                    ),
                  ],
                )),
          ),
        ),
      ),
    );
  }
}
