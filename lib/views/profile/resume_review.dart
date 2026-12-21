import 'package:flutter/material.dart';
import '../../services/opportunity_match.dart';
import '../../theme/app_theme.dart';

const resumeTypes = {
  'PROJECT': 'Project',
  'EXPERIENCE': 'Work experience',
  'INTERNSHIP': 'Internship',
  'CERTIFICATION': 'Certification',
  'COURSE': 'Course',
  'WORKSHOP': 'Workshop',
  'HACKATHON': 'Hackathon',
  'TRAINING': 'Training'
};
const resumeFields = {
  'name': 'Full name',
  'phone': 'Phone number',
  'github': 'GitHub',
  'linkedin': 'LinkedIn',
  'location': 'Location',
  'college': 'College',
  'department': 'Department or degree',
  'cgpa': 'CGPA out of 10',
  'batch': 'Batch',
  'semester': 'Semester',
  'role': 'Target role'
};
const sectionLabels = {
  'email': 'Résumé email',
  'summary': 'Professional summary',
  'objective': 'Career objective',
  'education': 'Education history',
  'languages': 'Languages',
  'softSkills': 'Soft skills',
  'achievements': 'Achievements',
  'links': 'Additional links',
  'other': 'Other sections'
};
String _signature(RecordMap e) =>
    ['type', 'title', 'organization'].map((k) => keyOf(e[k] ?? '')).join('|');
String _value(dynamic v) => v?.toString().trim() ?? '';

/// Merge suggestions with previously reviewed entries. Existing edits win until explicitly changed.
List<RecordMap> mergeEntries(List<RecordMap> saved, List<RecordMap> incoming) {
  final items = {for (final row in saved) _signature(row): RecordMap.from(row)};
  for (final row in incoming) {
    final value = RecordMap.from(row);
    final existing = items[_signature(value)];
    if (existing != null) {
      existing['source'] = value['source'];
      for (final key in value.keys) {
        if (_value(existing[key]).isEmpty) existing[key] = value[key];
      }
    } else {
      items[_signature(value)] = value;
    }
  }
  return items.values.toList();
}

class ResumeReview extends StatefulWidget {
  final RecordMap scan, saved;
  final Map<String, String> current;
  final List<String> skills;
  const ResumeReview(
      {super.key,
      required this.scan,
      required this.saved,
      required this.current,
      required this.skills});
  @override
  State<ResumeReview> createState() => _ResumeReviewState();
}

class _ResumeReviewState extends State<ResumeReview> {
  final values = <String, String>{}, sections = <String, String>{};
  final manual = <String>{};
  final form = GlobalKey<FormState>();
  late final List<RecordMap> rows;
  late final Set<RecordMap> included;
  final rejected = <String>{};
  List<String> get suggestions {
    final existing = widget.skills.map(canonical).toSet();
    return unique([
      ...words(widget.scan['declaredSkills'] ?? widget.scan['skills']),
      for (final row in rows.where(included.contains))
        ...words(row['skillsEarned'])
    ]).where((s) => !existing.contains(canonical(s))).toList();
  }

  Set<String> get selected =>
      suggestions.where((s) => !rejected.contains(canonical(s))).toSet();
  final incoming = <String, String>{};
  @override
  void initState() {
    super.initState();
    for (final k in resumeFields.keys) {
      final existing = widget.current[k] ?? '';
      final detected = _value(widget.scan[k]);
      values[k] = existing.isEmpty ? detected : existing;
      if (existing.isNotEmpty && detected.isNotEmpty && existing != detected)
        incoming[k] = detected;
    }
    for (final k in sectionLabels.keys) {
      final previous = _value(widget.saved['sections']?[k]);
      final detected = _value(
          k == 'email' ? widget.scan['email'] : widget.scan['sections']?[k]);
      sections[k] = previous.isEmpty ? detected : previous;
      if (previous.isNotEmpty && detected.isNotEmpty && previous != detected)
        incoming[k] = detected;
    }
    rows = mergeEntries(
        (widget.saved['entries'] as List? ?? []).cast<RecordMap>(),
        (widget.scan['entries'] as List? ?? []).cast<RecordMap>());
    included = rows.toSet();
  }

  Future<void> edit([RecordMap? row]) async {
    final result = await Navigator.push<RecordMap>(
        context, MaterialPageRoute(builder: (_) => _EntryEditor(row: row)));
    if (!mounted || result == null) return;
    setState(() {
      if (row == null) {
        rows.add(result);
        included.add(result);
      } else {
        row
          ..clear()
          ..addAll(result);
        included.add(row);
      }
    });
  }

  void finish() {
    if (!form.currentState!.validate()) return;
    final records = <RecordMap>[];
    final keys = <String>{};
    for (final row in rows.where(included.contains)) {
      if (!keys.add(_signature(row))) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Two entries have the same title, type and organisation. Edit or deselect one.')));
        return;
      }
      final record = RecordMap.from(row)..remove('source');
      record['skillsEarned'] = words(row['skillsEarned'])
          .where((s) => !rejected.contains(canonical(s)))
          .toList();
      if (_value(record['duration']).isEmpty) {
        record['duration'] = null;
        record['durationUnit'] = '';
      }
      records.add(record);
    }
    Navigator.pop(context, <String, dynamic>{
      'fields': values,
      'skills': unique([...widget.skills, ...selected]),
      'resume': {
        'sections': sections,
        'entries': records,
        'revision': widget.saved['revision'] ?? 0
      }
    });
  }

  Widget field(String k, String label, Map<String, String> target) {
    final single = target == values || k == 'email';
    return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextFormField(
              key: ValueKey('$k-${manual.contains(k)}'),
              initialValue: target[k],
              minLines: 1,
              maxLines: single ? 1 : 7,
              onChanged: (v) => target[k] = v.trim(),
              decoration: InputDecoration(labelText: label),
              validator: (v) {
                final value = _value(v);
                if (value.isEmpty) return null;
                if (k == 'email' &&
                    !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value))
                  return 'Check the email address';
                if (k == 'semester' && !RegExp(r'^[1-8]$').hasMatch(value))
                  return 'Use a semester from 1 to 8';
                if (k == 'cgpa') {
                  final n = double.tryParse(value);
                  if (n == null || !n.isFinite || n <= 0 || n > 10)
                    return 'Enter a CGPA out of 10';
                }
                return null;
              }),
          if (incoming.containsKey(k))
            TextButton.icon(
                icon: const Icon(Icons.swap_horiz),
                onPressed: () => setState(() {
                      final old = target[k]!;
                      target[k] = incoming[k]!;
                      incoming[k] = old;
                      if (!manual.add(k)) manual.remove(k);
                    }),
                label: Text(
                    'Use ${manual.contains(k) ? "previous" : "scanned"} value · ${incoming[k]}',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis))
        ]));
  }

  Widget heading(String title) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Text(title, style: Theme.of(context).textTheme.titleLarge));
  @override
  Widget build(BuildContext context) {
    final text = _value(widget.scan['text']);
    final suggestions = this.suggestions;
    final selected = this.selected;
    return Scaffold(
        appBar: AppBar(title: const Text('Review résumé')),
        bottomNavigationBar: SafeArea(
            child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 690),
                        child: SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                                onPressed: finish,
                                child: const Text('Continue to profile'))))))),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 730),
                child: Form(
                    key: form,
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                  padding: const EdgeInsets.all(18),
                                  decoration: BoxDecoration(
                                      color: const Color(0xffe1f1e8),
                                      borderRadius: BorderRadius.circular(18)),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                            '${selected.length} new skills  ·  ${included.length} experiences',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                    color: AppColors.tertiary,
                                                    fontWeight:
                                                        FontWeight.bold)),
                                        const SizedBox(height: 6),
                                        const Text(
                                            'Check the details below. Nothing changes until you save your profile.'),
                                        if (incoming.isNotEmpty)
                                          const Text(
                                              'Your saved values are selected where the résumé differs.'),
                                      ])),
                              for (final note in words(widget.scan['warnings']))
                                Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: Text(note,
                                        style: const TextStyle(
                                            color: AppColors.primary))),
                              if (text.isNotEmpty)
                                ExpansionTile(
                                    tilePadding: EdgeInsets.zero,
                                    title: const Text('Check extracted text'),
                                    children: [SelectableText(text)]),
                              heading('Personal details'),
                              for (final k in [
                                'name',
                                'phone',
                                'github',
                                'linkedin',
                                'location'
                              ])
                                field(k, resumeFields[k]!, values),
                              field('email', sectionLabels['email']!, sections),
                              const Text('Your sign-in email stays the same.'),
                              heading('Education and career'),
                              for (final k in [
                                'college',
                                'department',
                                'cgpa',
                                'batch',
                                'semester',
                                'role'
                              ])
                                field(k, resumeFields[k]!, values),
                              if (suggestions.isNotEmpty) ...[
                                heading('Skills to add'),
                                const Text(
                                    'Deselect any skill you haven’t used. You can add or rate skills on the next screen.'),
                                Wrap(spacing: 7, children: [
                                  for (final s in suggestions)
                                    FilterChip(
                                        label: Text(s),
                                        selected: selected.contains(s),
                                        onSelected: (v) => setState(() {
                                              if (v) {
                                                rejected.remove(canonical(s));
                                              } else {
                                                rejected.add(canonical(s));
                                              }
                                            }))
                                ])
                              ],
                              heading('Experience history'),
                              const Text(
                                  'Tap an entry to edit it. Deselecting a saved import removes that entry on save. Manually added history stays intact. Skills suggested only by an excluded entry also disappear.'),
                              const SizedBox(height: 10),
                              for (final row in rows)
                                Card(
                                    child: ListTile(
                                        contentPadding: const EdgeInsets.only(
                                            left: 4, right: 10),
                                        leading: Checkbox(
                                            value: included.contains(row),
                                            onChanged: (v) => setState(() {
                                                  if (v == true) {
                                                    included.add(row);
                                                  } else {
                                                    included.remove(row);
                                                  }
                                                })),
                                        title: Text(row['title'] ?? '',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold)),
                                        subtitle: Text([
                                          resumeTypes[row['type']],
                                          row['organization'],
                                          row['dateLabel'],
                                          ...words(row['skillsEarned'])
                                        ]
                                            .where((s) => _value(s).isNotEmpty)
                                            .join(' · ')),
                                        trailing:
                                            const Icon(Icons.edit_outlined),
                                        onTap: () => edit(row))),
                              OutlinedButton.icon(
                                  onPressed: () => edit(),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Add a missing entry')),
                              heading('Résumé sections'),
                              const Text(
                                  'These sections are private. Check them before exporting your résumé.'),
                              const SizedBox(height: 12),
                              for (final k in sectionLabels.keys.where((k) =>
                                  k != 'email' && sections[k]!.isNotEmpty))
                                field(k, sectionLabels[k]!, sections),
                              ExpansionTile(
                                  tilePadding: EdgeInsets.zero,
                                  title: const Text('Add a section'),
                                  children: [
                                    for (final k in sectionLabels.keys.where(
                                        (k) =>
                                            k != 'email' &&
                                            sections[k]!.isEmpty))
                                      field(k, sectionLabels[k]!, sections)
                                  ]),
                              const Text(
                                  'Class mentors can see your academic profile, professional links, skills and experience history. Imported certificates are self-reported. Use the scanner to check the original.')
                            ]))))));
  }
}

class _EntryEditor extends StatefulWidget {
  final RecordMap? row;
  const _EntryEditor({this.row});
  @override
  State<_EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<_EntryEditor> {
  final form = GlobalKey<FormState>();
  late final RecordMap entry =
      RecordMap.from(widget.row ?? {'type': 'PROJECT'});
  late String unit =
      _value(entry['durationUnit']).isEmpty ? 'weeks' : entry['durationUnit'];
  Widget field(String key, String label, {int lines = 1}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
          initialValue: key == 'skillsEarned'
              ? words(entry[key]).join(', ')
              : _value(entry[key]),
          minLines: 1,
          maxLines: lines,
          onSaved: (s) => entry[key] = key == 'skillsEarned'
              ? unique((s ?? '').split(',').map((v) => v.trim()))
              : _value(s),
          decoration: InputDecoration(labelText: label),
          validator: (s) {
            final v = _value(s);
            if (v.isEmpty) return key == 'title' ? 'Add a title' : null;
            if (key == 'duration') {
              final n = double.tryParse(v);
              if (n == null || !n.isFinite || n <= 0)
                return 'Use a positive number';
            }
            if (key == 'workUrl' && postingLink(v) == null)
              return 'Use an https:// link';
            if (key.endsWith('Date')) {
              final d = DateTime.tryParse(v);
              if (d == null || dayStamp(d) != v)
                return 'Use YYYY-MM-DD or leave blank';
              if (key == 'completionDate' && d.isAfter(DateTime.now()))
                return 'This date is in the future';
            }
            return null;
          }));
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Edit experience')),
      body: Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Form(
                  key: form,
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_value(entry['source']).isNotEmpty)
                              ExpansionTile(
                                  title: const Text('Source text'),
                                  children: [SelectableText(entry['source'])]),
                            DropdownButtonFormField<String>(
                                isExpanded: true,
                                value: entry['type'],
                                decoration:
                                    const InputDecoration(labelText: 'Type'),
                                items: [
                                  for (final t in resumeTypes.entries)
                                    DropdownMenuItem(
                                        value: t.key, child: Text(t.value))
                                ],
                                onChanged: (v) => entry['type'] = v),
                            const SizedBox(height: 12),
                            field('title', 'Title'),
                            field('organization', 'Organisation or issuer'),
                            field('outcome', 'What you did', lines: 7),
                            field('skillsEarned', 'Skills, separated by commas',
                                lines: 3),
                            field('workUrl', 'Work or credential link'),
                            DropdownButtonFormField<int>(
                                isExpanded: true,
                                value: entry['semester'] ?? 0,
                                decoration: const InputDecoration(
                                    labelText: 'Semester'),
                                items: [
                                  const DropdownMenuItem(
                                      value: 0, child: Text('Not specified')),
                                  for (int i = 1; i <= 8; i++)
                                    DropdownMenuItem(
                                        value: i, child: Text('Semester $i'))
                                ],
                                onChanged: (v) =>
                                    entry['semester'] = v == 0 ? null : v),
                            const SizedBox(height: 12),
                            field('dateLabel', 'Dates as shown on résumé'),
                            field('startDate', 'Start date (YYYY-MM-DD)'),
                            field('completionDate', 'Completed (YYYY-MM-DD)'),
                            Row(children: [
                              Expanded(child: field('duration', 'Duration')),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: DropdownButtonFormField<String>(
                                      isExpanded: true,
                                      value: unit,
                                      decoration: const InputDecoration(
                                          labelText: 'Unit'),
                                      items: [
                                        for (final s in [
                                          'hours',
                                          'days',
                                          'weeks',
                                          'months',
                                          'years'
                                        ])
                                          DropdownMenuItem(
                                              value: s, child: Text(s))
                                      ],
                                      onChanged: (v) => unit = v!))
                            ]),
                            FilledButton(
                                onPressed: () {
                                  if (!form.currentState!.validate()) return;
                                  form.currentState!.save();
                                  if (_value(entry['startDate']).isNotEmpty &&
                                      _value(entry['completionDate'])
                                          .isNotEmpty &&
                                      entry['startDate'].compareTo(
                                              entry['completionDate']) >
                                          0) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                            content: Text(
                                                'Completion must follow the start date.')));
                                    return;
                                  }
                                  entry['durationUnit'] = unit;
                                  Navigator.pop(context, entry);
                                },
                                child: const Text('Done'))
                          ]))))));
}
