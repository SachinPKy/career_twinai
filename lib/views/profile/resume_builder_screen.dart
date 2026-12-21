import 'student_profile_editor_screen.dart';
import '../../services/portfolio_service.dart';
import '../../services/resume_history.dart';
import '../../services/opportunity_match.dart';
import '../planner/posting_form.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:printing/printing.dart';
import '../../theme/app_theme.dart';
import '../../providers/student_provider.dart';
import '../../models/resume_model.dart';
import '../../services/resume_builder_service.dart';
import '../../services/student_activity_service.dart';
import '../../services/pdf_service.dart';
import '../../services/ai_model_service.dart';

class ResumeBuilderScreen extends StatefulWidget {
  const ResumeBuilderScreen({super.key});

  @override
  State<ResumeBuilderScreen> createState() => _ResumeBuilderScreenState();
}

class _ResumeBuilderScreenState extends State<ResumeBuilderScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ResumeBuilderService _resumeService = ResumeBuilderService();
  final AiModelService _aiService = AiModelService();
  late ResumeData _resumeData;
  bool _isInitialized = false;
  bool _recordsOnly = true;
  bool _updating = false;
  RecordMap? _posting;
  List<String> _missing = [];
  String? _historyMessage;
  String _initializedStudentId = '';
  String _initializedProfileFingerprint = '';
  bool _hasUserEditedResume = false;
  bool _isGeneratingSummary = false;
  int _selectedDocumentFormat =
      0; // 0 = Standard Technical Resume (PDF 1), 1 = Targeted Industry CV (PDF 2)

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  final TextEditingController _linkedinController = TextEditingController();
  final TextEditingController _githubController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _summaryController = TextEditingController();
  final TextEditingController _objectiveController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final studentProvider =
        Provider.of<StudentProvider>(context, listen: false);
    final profile = studentProvider.profile;
    final profileFingerprint = [
      profile.uid,
      profile.displayName,
      profile.email,
      profile.phoneNumber,
      profile.location,
      profile.applicantRole,
      profile.careerPath,
      profile.departmentName,
      profile.collegeName,
      profile.batchName,
      profile.currentGpa,
      profile.skillNames,
    ].join('|');
    final profileFinishedLoading = _initializedStudentId == profile.uid &&
        _initializedProfileFingerprint != profileFingerprint &&
        !_hasUserEditedResume &&
        !_updating;
    if (!_isInitialized ||
        (_initializedStudentId != profile.uid && profile.uid.isNotEmpty) ||
        profileFinishedLoading) {
      _initializedStudentId = profile.uid;
      _initializedProfileFingerprint = profileFingerprint;
      _loadDraft(studentProvider);
    }
  }

  void _loadDraft(StudentProvider studentProvider) {
    final profile = studentProvider.profile;
    _hasUserEditedResume = false;
    _posting = null;
    _missing = [];
    _historyMessage = 'Loading your activity history…';
    _resumeData = _recordsOnly
        ? _resumeService.fromRecords(profile)
        : _resumeService.generateDefaultResume(profile);
    _nameController.text = _resumeData.fullName;
    _emailController.text = _resumeData.email;
    _phoneController.text = _resumeData.phone;
    _locationController.text = _resumeData.location;
    _linkedinController.text = _resumeData.linkedinUrl;
    _githubController.text = _resumeData.githubUrl;
    _titleController.text = _resumeData.applicantTitle;
    _summaryController.text = _resumeData.summary;
    _objectiveController.text = _resumeData.careerObjective;
    _isInitialized = true;
    _loadStudentHistory(studentProvider);
  }

  Future<void> _toggleRecords(StudentProvider provider, bool value) async {
    if (_hasUserEditedResume) {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('Replace this draft?'),
                  content: const Text(
                      'Switching will discard edits to the current draft. Your profile and activity history are unchanged.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Replace draft')),
                  ]));
      if (!mounted || confirmed != true) return;
    }
    setState(() {
      _recordsOnly = value;
      _loadDraft(provider);
    });
  }

  Future<void> _loadStudentHistory(StudentProvider studentProvider) async {
    final studentId = studentProvider.profile.uid;
    final draft = _resumeData;
    if (studentId.isEmpty || !_recordsOnly) {
      _historyMessage = null;
      return;
    }
    try {
      final saved = await PortfolioService.resumeProfile();
      final records = await StudentActivityService().getActivities(studentId);
      if (!mounted ||
          draft != _resumeData ||
          studentProvider.profile.uid != studentId) return;
      setState(() {
        applyResumeHistory(draft, RecordMap.from(saved['sections']), records,
            applyContact: !_hasUserEditedResume);
        if (!_hasUserEditedResume) {
          _emailController.text = draft.email;
          _summaryController.text = draft.summary;
          _objectiveController.text = draft.careerObjective;
        }
        _historyMessage = null;
      });
    } catch (error) {
      if (mounted && draft == _resumeData)
        setState(() => _historyMessage =
            'Activity history unavailable. Reconnect and reopen the builder before exporting.');
    }
  }

  Future<void> _updateResume(StudentProvider provider,
      {bool tailor = false}) async {
    if (_updating) return;
    setState(() => _updating = true);
    try {
      RecordMap? posting = _posting;
      if (tailor) {
        final catalog = await RoleCatalog.load();
        if (!mounted) return;
        posting = await Navigator.push<RecordMap>(
            context,
            MaterialPageRoute(
                builder: (_) => PostingForm(
                    catalog: catalog, initial: _posting, tailoring: true)));
        if (posting == null || !mounted) return;
      }
      if (!_recordsOnly) {
        await _toggleRecords(provider, true);
        if (!mounted || !_recordsOnly) return;
      }
      final id = provider.profile.uid;
      await provider.loadStudentProfile(id, requireEnrollment: true);
      if (!mounted || provider.profile.uid != id) return;
      final p = provider.profile;
      final draft = _resumeData;
      draft.skillsMatrix = [
        CategorizedSkill(category: 'Skills', skills: p.skillNames)
      ];
      await _loadStudentHistory(provider);
      if (!mounted || _historyMessage != null || draft != _resumeData) return;
      final skills = unique(draft.skillsMatrix.expand((group) => group.skills));
      final target = posting ??
          {
            'role': p.careerPath,
            'requiredSkills':
                provider.skillGapAnalysis?.targetRole.requiredSkills ??
                    <String>[]
          };
      final match = OpportunityMatch({'skills': skills}, target);
      final required = match.requirements.map(canonical).toSet();
      final priority =
          skills.where((s) => required.contains(canonical(s))).toList();
      final other =
          skills.where((s) => !required.contains(canonical(s))).toList();
      draft.skillsMatrix = [
        if (priority.isNotEmpty)
          CategorizedSkill(category: 'Relevant skills', skills: priority),
        if (other.isNotEmpty)
          CategorizedSkill(category: 'Other skills', skills: other),
      ];
      final company = (target['company'] ?? '').toString().trim();
      final role = (target['role'] ?? '').toString().trim();
      final label = company.isEmpty ? role : '$role at $company';
      if (role.isNotEmpty && (tailor || !_hasUserEditedResume)) {
        _titleController.text = draft.applicantTitle = label;
        draft.targetRole = role;
      }
      if (tailor) {
        _selectedDocumentFormat = 1;
        final focus = priority.isEmpty
            ? ''
            : ' Relevant skills include ${priority.join(', ')}.';
        _objectiveController.text =
            draft.careerObjective = 'Seeking a position as $label.$focus';
      }
      int relevance(String text) => priority
          .where((skill) => RegExp(
                  r'(^|[^a-zA-Z0-9+#])' +
                      RegExp.escape(skill) +
                      r'(?=$|[^a-zA-Z0-9+#])',
                  caseSensitive: false)
              .hasMatch(text))
          .length;
      draft.projects.sort(
          (a, b) => relevance(b.techStack).compareTo(relevance(a.techStack)));
      draft.experiences.sort((a, b) => relevance(b.bullets.join(' '))
          .compareTo(relevance(a.bullets.join(' '))));
      setState(() {
        _posting = posting;
        _missing = match.missing;
        _hasUserEditedResume = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text('Résumé updated with ${skills.length} recorded skills.')));
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('Could not refresh your records. Please try again.')));
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _locationController.dispose();
    _linkedinController.dispose();
    _githubController.dispose();
    _titleController.dispose();
    _summaryController.dispose();
    _objectiveController.dispose();
    super.dispose();
  }

  Future<void> _import(StudentProvider provider) async {
    if (_hasUserEditedResume) {
      final allow = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('Replace the draft after import?'),
                  content: const Text(
                      'Saving the imported profile will rebuild this draft and replace unsaved edits.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Continue'))
                  ]));
      if (allow != true || !mounted) return;
    }
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                const StudentProfileEditorScreen(importOnOpen: true)));
    if (saved == true && mounted)
      setState(() {
        _recordsOnly = true;
        _loadDraft(provider);
      });
  }

  void _triggerDownload() async {
    final studentProvider =
        Provider.of<StudentProvider>(context, listen: false);
    final isCv = _selectedDocumentFormat == 1;

    try {
      await PdfService.downloadCv(
        studentProvider.profile,
        isTargetedCv: isCv,
        customData: _resumeData,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${isCv ? "Targeted Industry CV" : "Standard Technical Resume"} sent to the print dialog.',
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.green.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Download action failed: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final studentProvider = Provider.of<StudentProvider>(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Resume builder'),
        backgroundColor: AppColors.surface,
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.onSurfaceVariant,
          indicatorColor: AppColors.primary,
          tabs: const [
            Tab(icon: Icon(Icons.edit_note), text: 'Edit details'),
            Tab(icon: Icon(Icons.picture_as_pdf), text: 'Preview & export'),
          ],
        ),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildEditorTab(studentProvider),
            _buildPdfPreviewTab(studentProvider),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // TAB 1: EDITOR TAB
  // =========================================================================
  Widget _buildEditorTab(StudentProvider studentProvider) {
    final atsScore = _resumeData.atsScore;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 8, runSpacing: 6, children: [
            OutlinedButton.icon(
                onPressed: _updating ? null : () => _import(studentProvider),
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('Import résumé')),
            FilledButton.icon(
                onPressed:
                    _updating ? null : () => _updateResume(studentProvider),
                icon: const Icon(Icons.sync),
                label: const Text('Update résumé')),
            OutlinedButton.icon(
                onPressed: _updating
                    ? null
                    : () => _updateResume(studentProvider, tailor: true),
                icon: const Icon(Icons.business_center_outlined),
                label: const Text('Tailor to a job')),
          ]),
          if (_updating) const LinearProgressIndicator(),
          if (_posting != null) Text('Target · ${_resumeData.applicantTitle}'),
          if (_missing.isNotEmpty)
            Text('Skills still to build · ${_missing.join(", ")}'),
          SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Use my records only'),
              subtitle: Text(_recordsOnly
                  ? 'Profile and activity history. Review your draft before sharing.'
                  : 'Turn on to remove all sample entries.'),
              value: _recordsOnly,
              onChanged: _isGeneratingSummary || _updating
                  ? null
                  : (value) => _toggleRecords(studentProvider, value)),
          if (_historyMessage != null) Text(_historyMessage!),
          if (_resumeData.containsSampleData) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE8B879)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: Color(0xFF9A4A22)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Demo resume content is included to show the complete layout. Replace every sample item with your own verified details before using or sharing this resume.',
                      style: TextStyle(color: Color(0xFF70421F), fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          // Profile completeness indicator, not an ATS prediction.
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.primary, AppColors.primary.withBlue(180)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x331B365D),
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.workspace_premium,
                            color: Colors.white, size: 22),
                        SizedBox(width: 8),
                        Text(
                          'Resume completeness',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15),
                        ),
                      ],
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * 0.58,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _titleController.text.trim().isEmpty
                              ? 'Add a target role'
                              : _titleController.text.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: atsScore / 100.0,
                          minHeight: 10,
                          backgroundColor: Colors.white.withOpacity(0.3),
                          valueColor:
                              const AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '$atsScore%',
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Based on the sections filled in this draft.',
                  style: TextStyle(
                      color: Colors.white.withOpacity(0.9), fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 2. Format Selection
          const Text(
            'Document format',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: const Text('Résumé'),
                  selected: _selectedDocumentFormat == 0,
                  onSelected: (sel) {
                    if (sel) setState(() => _selectedDocumentFormat = 0);
                  },
                  selectedColor: AppColors.primary.withOpacity(0.15),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: _selectedDocumentFormat == 0
                        ? AppColors.primary
                        : Colors.black87,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: const Text('Targeted CV'),
                  selected: _selectedDocumentFormat == 1,
                  onSelected: (sel) {
                    if (sel) setState(() => _selectedDocumentFormat = 1);
                  },
                  selectedColor: AppColors.primary.withOpacity(0.15),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: _selectedDocumentFormat == 1
                        ? AppColors.primary
                        : Colors.black87,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 3. Personal & Contact Information
          const Text(
            'Header & Contact Information',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 10),
          _buildTextField(_nameController, 'Full Name', Icons.person),
          const SizedBox(height: 10),
          _buildTextField(
              _titleController, 'Applicant Title / Role', Icons.badge),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                  child:
                      _buildTextField(_emailController, 'Email', Icons.email)),
              const SizedBox(width: 10),
              Expanded(
                  child:
                      _buildTextField(_phoneController, 'Phone', Icons.phone)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                  child: _buildTextField(
                      _locationController, 'Location', Icons.location_on)),
              const SizedBox(width: 10),
              Expanded(
                  child: _buildTextField(
                      _linkedinController, 'LinkedIn URL', Icons.link)),
            ],
          ),
          const SizedBox(height: 10),
          _buildTextField(_githubController, 'GitHub URL', Icons.code),
          const SizedBox(height: 20),

          // 4. Summaries
          Wrap(
            spacing: 4,
            runSpacing: 0,
            alignment: WrapAlignment.spaceBetween,
            children: [
              const Text('Professional Summary',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
              TextButton.icon(
                onPressed: _isGeneratingSummary
                    ? null
                    : () async {
                        setState(() => _isGeneratingSummary = true);
                        final studentProvider = Provider.of<StudentProvider>(
                            context,
                            listen: false);
                        final p = studentProvider.profile;
                        final role = p.applicantRole.trim().isNotEmpty
                            ? p.applicantRole.trim()
                            : p.careerPath;
                        final skills = p.skillNames.join(', ');
                        final prompt = '''
Write a concise 2-sentence resume summary using only these student-reported details.
Department: ${p.departmentName}
Target role: ${role.isEmpty ? 'not provided' : role}
Recorded skills: ${skills.isEmpty ? 'none yet' : skills}
Do not invent experience, projects, certifications, achievements, or skills. Omit missing information.
''';
                        try {
                          final remote =
                              await _aiService.generateResponse(prompt);
                          final result = remote.trim().isNotEmpty
                              ? remote.trim()
                              : [
                                  if (p.departmentName.trim().isNotEmpty)
                                    'Student in ${p.departmentName.trim()}.',
                                  if (role.trim().isNotEmpty)
                                    'Interested in $role opportunities.',
                                  if (skills.isNotEmpty)
                                    'Skills include $skills.',
                                ].join(' ');
                          if (mounted && result.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Add skills or a career goal to your profile first.')));
                          }
                          if (mounted && result.isNotEmpty) {
                            setState(() {
                              _summaryController.text = result;
                              _resumeData.summary = result;
                              _hasUserEditedResume = true;
                            });
                          }
                        } catch (_) {}
                        if (mounted) {
                          setState(() => _isGeneratingSummary = false);
                        }
                      },
                icon: _isGeneratingSummary
                    ? const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.auto_awesome,
                        size: 14, color: AppColors.primary),
                label: Text(
                  _isGeneratingSummary
                      ? 'AI Thinking...'
                      : 'AI Auto-Write Summary',
                  style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _summaryController,
            maxLines: 3,
            onChanged: (val) => setState(() {
              _hasUserEditedResume = true;
              _resumeData.summary = val;
            }),
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Professional summary text...',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
              fillColor: AppColors.surfaceContainerLowest,
            ),
          ),
          const SizedBox(height: 14),

          const Text('Career Objective (Targeted CV)',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          TextField(
            controller: _objectiveController,
            maxLines: 3,
            onChanged: (val) => setState(() {
              _hasUserEditedResume = true;
              _resumeData.careerObjective = val;
            }),
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Career objective text for CV...',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
              fillColor: AppColors.surfaceContainerLowest,
            ),
          ),
          const SizedBox(height: 20),

          // 5. Skills Matrix
          const Text(
            'Categorized Technical Skills',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 10),
          ..._resumeData.skillsMatrix.map(
            (cat) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              elevation: 0,
              color: AppColors.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFFE8E3DC)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cat.category,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AppColors.primary)),
                    const SizedBox(height: 6),
                    Text(cat.skills.join(', '),
                        style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Action to Preview & Download
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                _tabController.animateTo(1);
              },
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('Preview PDF',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildTextField(
      TextEditingController controller, String label, IconData icon) {
    return TextField(
      controller: controller,
      onChanged: (val) {
        _hasUserEditedResume = true;
        if (label == 'Full Name') _resumeData.fullName = val;
        if (label == 'Applicant Title / Role') _resumeData.applicantTitle = val;
        if (label == 'Email') _resumeData.email = val;
        if (label == 'Phone') _resumeData.phone = val;
        if (label == 'Location') _resumeData.location = val;
        if (label == 'LinkedIn URL') _resumeData.linkedinUrl = val;
        if (label == 'GitHub URL') _resumeData.githubUrl = val;
        setState(() {});
      },
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 18),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: AppColors.surfaceContainerLowest,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
    );
  }

  // =========================================================================
  // TAB 2: LIVE PDF PREVIEW & DOWNLOAD TAB
  // =========================================================================
  Widget _buildPdfPreviewTab(StudentProvider studentProvider) {
    if (_historyMessage != null || _updating)
      return Center(
          child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(_historyMessage ?? 'Updating résumé…')));
    final bool isCv = _selectedDocumentFormat == 1;

    return Column(
      children: [
        // Format Switcher Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: AppColors.surface,
          child: Row(
            children: [
              Expanded(
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment<int>(
                      value: 0,
                      label: Text('Résumé'),
                      icon: Icon(Icons.description, size: 16),
                    ),
                    ButtonSegment<int>(
                      value: 1,
                      label: Text('Targeted CV'),
                      icon: Icon(Icons.badge, size: 16),
                    ),
                  ],
                  selected: {_selectedDocumentFormat},
                  onSelectionChanged: (Set<int> newSelection) {
                    setState(() {
                      _selectedDocumentFormat = newSelection.first;
                    });
                  },
                ),
              ),
            ],
          ),
        ),

        // Live PDF Render View (using printing PdfPreview)
        Expanded(
          child: PdfPreview(
            build: (format) async {
              if (_selectedDocumentFormat == 1) {
                return await PdfService.generateTargetedCvPdf(_resumeData);
              } else {
                return await PdfService.generateStandardResumePdf(_resumeData);
              }
            },
            allowPrinting: true,
            allowSharing: true,
            canChangeOrientation: false,
            canChangePageFormat: false,
            pdfFileName: isCv
                ? 'CV_${_resumeData.fullName.replaceAll(' ', '_')}.pdf'
                : 'Resume_${_resumeData.fullName.replaceAll(' ', '_')}.pdf',
          ),
        ),

        // Floating Action Download Bar
        Container(
          padding: const EdgeInsets.all(12),
          color: AppColors.surface,
          child: SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _triggerDownload,
              icon: const Icon(Icons.download),
              label: Text(
                'Download ${isCv ? "Targeted CV" : "Standard Resume"} PDF to Local Device',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
