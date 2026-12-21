import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../theme/app_theme.dart';
import '../../providers/student_provider.dart';

class AcademicSetupDialog extends StatefulWidget {
  const AcademicSetupDialog({super.key});

  static void show(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => const AcademicSetupDialog(),
    );
  }

  @override
  State<AcademicSetupDialog> createState() => _AcademicSetupDialogState();
}

class _AcademicSetupDialogState extends State<AcademicSetupDialog> {
  late int _selectedSemester;
  final _form = GlobalKey<FormState>();
  late String _department, _goal;
  late double _currentCgpa, _targetCgpa, _dailyHours;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final profile =
        Provider.of<StudentProvider>(context, listen: false).profile;
    _selectedSemester = profile.currentSemesterNum;
    _department = profile.departmentName;
    _goal = profile.careerPath;
    _currentCgpa = profile.currentGpa;
    _targetCgpa = profile.targetGpa;
    _dailyHours = profile.weeklyStudyHours / 7;
  }

  Future<void> _saveSetup() async {
    if (_saving || !_form.currentState!.validate()) return;
    _form.currentState!.save();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<StudentProvider>().updateAcademicSetup(
          currentSemesterNum: _selectedSemester,
          departmentName: _department,
          targetRole: _goal,
          currentGpa: _currentCgpa,
          targetGpa: _targetCgpa,
          dailyHours: _dailyHours);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted)
        setState(() {
          _saving = false;
          _error = 'Could not save. Check your connection and try again.';
        });
    }
  }

  Widget _number(
          String name, double value, double max, ValueChanged<double> save) =>
      TextFormField(
          initialValue: value > 0 ? value.toStringAsFixed(2) : '',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: name),
          validator: (s) {
            if ((s ?? '').trim().isEmpty) return null;
            final n = double.tryParse(s!.trim());
            return n == null || !n.isFinite || n < 0 || n > max
                ? 'Enter a value between 0 and $max'
                : null;
          },
          onSaved: (s) => save(double.tryParse(s?.trim() ?? '') ?? 0));

  @override
  Widget build(BuildContext context) {
    return Dialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                    key: _form,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [
                            Expanded(
                                child: Text('Academic plan',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge)),
                            IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: _saving
                                    ? null
                                    : () => Navigator.pop(context))
                          ]),
                          const Text(
                              'Leave unavailable results blank. A missing CGPA needs review when a posting specifies a cutoff.'),
                          const SizedBox(height: 16),
                          // Semester Selector
                          const Text('Current Academic Semester',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: List.generate(8, (i) {
                              final sem = i + 1;
                              final isSelected = _selectedSemester == sem;
                              return ChoiceChip(
                                label: Text('Sem $sem'),
                                selected: isSelected,
                                selectedColor: AppColors.primary,
                                labelStyle: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : AppColors.onSurface,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                                onSelected: (_) =>
                                    setState(() => _selectedSemester = sem),
                              );
                            }),
                          ),
                          const SizedBox(height: 14),

                          TextFormField(
                              initialValue: _department,
                              decoration: const InputDecoration(
                                  labelText: 'Department'),
                              onSaved: (s) => _department = s!.trim()),
                          const SizedBox(height: 12),
                          TextFormField(
                              initialValue: _goal,
                              decoration: const InputDecoration(
                                  labelText: 'Target role',
                                  hintText: 'Data Analyst'),
                              onSaved: (s) => _goal = s!.trim()),
                          const SizedBox(height: 12),
                          _number('Current CGPA', _currentCgpa, 10,
                              (v) => _currentCgpa = v),
                          const SizedBox(height: 12),
                          _number('Target CGPA', _targetCgpa, 10,
                              (v) => _targetCgpa = v),
                          const SizedBox(height: 12),
                          _number('Daily study hours', _dailyHours, 24,
                              (v) => _dailyHours = v),
                          if (_error != null)
                            Text(_error!,
                                style: const TextStyle(color: AppColors.error)),
                          const SizedBox(height: 16),
                          FilledButton(
                              onPressed: _saving ? null : _saveSetup,
                              child: Text(_saving ? 'Saving…' : 'Save plan')),
                        ])))));
  }
}
