import 'package:flutter/material.dart';
import '../../services/opportunity_match.dart';

class PostingForm extends StatefulWidget {
  final RoleCatalog catalog;
  final RecordMap? initial;
  final bool tailoring;
  const PostingForm(
      {super.key, required this.catalog, this.initial, this.tailoring = false});
  @override
  State<PostingForm> createState() => _PostingFormState();
}

class _PostingFormState extends State<PostingForm> {
  final form = GlobalKey<FormState>();
  final posting = TextEditingController(), skills = TextEditingController();
  late final RecordMap draft;
  late DateTime? deadline;
  String? hint;
  @override
  void initState() {
    super.initState();
    draft = {...?widget.initial};
    deadline = closingDate(draft['deadline']);
    skills.text = words(draft['requiredSkills']).join(', ');
  }

  @override
  void dispose() {
    posting.dispose();
    skills.dispose();
    super.dispose();
  }

  void submit() {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    Navigator.pop(
        context,
        <String, dynamic>{
          ...draft,
          'deadline': deadline == null ? null : dayStamp(deadline!),
          'requiredSkills': unique(skills.text.split(',').map((s) => s.trim())),
          if (!widget.tailoring)
            'eligibleDepartments': unique((draft['departments'] as String)
                .split(',')
                .map((s) => s.trim())),
          if (!widget.tailoring) 'minCgpa': double.tryParse(draft['minCgpa']),
          if (!widget.tailoring)
            'minSemester': int.tryParse(draft['minSemester']),
          'origin': 'Personal posting',
        }..remove('departments'));
  }

  Widget field(String key, String label, {bool required = false, int? max}) {
    return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
            initialValue: key == 'departments'
                ? words(draft['eligibleDepartments']).join(', ')
                : draft[key]?.toString(),
            maxLength: key == 'sourceUrl' ? 1024 : 200,
            keyboardType: max == null
                ? TextInputType.text
                : const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: label, counterText: ''),
            validator: (raw) {
              final v = raw?.trim() ?? '';
              if (v.isEmpty) return required ? 'Required' : null;
              if (key == 'sourceUrl' && postingLink(v) == null)
                return 'Use the full https:// link';
              if (max != null) {
                final value =
                    key == 'minSemester' ? int.tryParse(v) : double.tryParse(v);
                if (value == null ||
                    !value.isFinite ||
                    value <= 0 ||
                    value > max) return 'Check the number';
              }
              return null;
            },
            onSaved: (v) => draft[key] = v!.trim()));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title:
              Text(widget.tailoring ? 'Tailor résumé' : 'Compare a posting')),
      body: Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 670),
              child: Form(
                  key: form,
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                                widget.tailoring
                                    ? 'Which job are you applying for?'
                                    : 'Bring a job or internship',
                                style:
                                    Theme.of(context).textTheme.headlineLarge),
                            const SizedBox(height: 8),
                            const Text(
                                'Paste just the requirements. Suggestions use a local list of skills. The pasted text stays on this screen.'),
                            const SizedBox(height: 16),
                            TextField(
                                controller: posting,
                                minLines: 3,
                                maxLines: 7,
                                maxLength: 12000,
                                decoration: const InputDecoration(
                                    labelText: 'Requirements from the listing',
                                    hintText:
                                        'Experience with Python, SQL and Git…')),
                            Align(
                                alignment: Alignment.centerLeft,
                                child: OutlinedButton.icon(
                                    onPressed: () {
                                      final found =
                                          widget.catalog.suggest(posting.text);
                                      skills.text = unique([
                                        ...skills.text
                                            .split(',')
                                            .map((s) => s.trim()),
                                        ...found
                                      ]).join(', ');
                                      setState(() => hint = found.isEmpty
                                          ? 'No known terms found. Enter skills manually.'
                                          : 'Found ${found.length} possible skills. Remove optional skills and check for missing ones.');
                                    },
                                    icon: const Icon(Icons.manage_search),
                                    label: const Text('Suggest skills'))),
                            if (hint != null) Text(hint!),
                            const SizedBox(height: 18),
                            TextFormField(
                                controller: skills,
                                minLines: 1,
                                maxLines: 5,
                                maxLength: 800,
                                decoration: const InputDecoration(
                                    labelText:
                                        'Required skills, separated by commas'),
                                validator: (v) =>
                                    unique((v ?? '').split(',')).isEmpty
                                        ? 'Enter at least one skill'
                                        : null),
                            field('role', 'Role', required: true),
                            field('company', 'Company or organisation'),
                            if (!widget.tailoring) ...[
                              field('sourceUrl',
                                  'Original posting URL (optional)'),
                              const Text(
                                  'Add only the cutoffs the employer lists. Check other conditions in the original posting.'),
                              const SizedBox(height: 12),
                              Row(children: [
                                Expanded(
                                    child:
                                        field('minCgpa', 'Min. CGPA', max: 10)),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: field('minSemester', 'Min. semester',
                                        max: 8))
                              ]),
                              field('departments',
                                  'Eligible departments, separated by commas'),
                              Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    OutlinedButton.icon(
                                        onPressed: () async {
                                          final date = await showDatePicker(
                                              context: context,
                                              initialDate:
                                                  deadline ?? DateTime.now(),
                                              firstDate: DateTime(2000),
                                              lastDate: DateTime(2100));
                                          if (date != null && mounted)
                                            setState(() => deadline = date);
                                        },
                                        icon: const Icon(Icons.event),
                                        label: Text(deadline == null
                                            ? 'Set deadline'
                                            : 'Apply by ${dayStamp(deadline!)}')),
                                    if (deadline != null)
                                      TextButton(
                                          onPressed: () =>
                                              setState(() => deadline = null),
                                          child: const Text('Clear date'))
                                  ]),
                            ] else
                              const Text(
                                  'The draft will highlight skills and work you have recorded. Check the title and objective before exporting.'),
                            const SizedBox(height: 22),
                            FilledButton(
                                onPressed: submit,
                                child: Text(widget.tailoring
                                    ? 'Update draft for this job'
                                    : 'Compare requirements')),
                          ]))))));
}
