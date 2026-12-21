import '../alerts/notification_center.dart';
import '../../services/class_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'reminders.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/student_provider.dart';
import '../../services/opportunity_match.dart';
import '../../theme/app_theme.dart';
import 'student_experience_screen.dart';

class LearningOption {
  final String title, provider, url, kind;
  final List<String> skills;
  final String mode, place;
  final DateTime? date;
  final String? id;
  const LearningOption(
      this.title, this.provider, this.url, this.kind, this.skills,
      {this.mode = 'Online', this.place = '', this.date, this.id});
  List<String> relevant(List<String> focus) =>
      focus.where((s) => skills.map(canonical).contains(canonical(s))).toList();
}

const official = [
  LearningOption(
      'Python for Beginners',
      'Python Software Foundation',
      'https://www.python.org/about/gettingstarted/',
      'Course',
      ['Python', 'Pandas']),
  LearningOption(
      'Query and modify data with Transact-SQL',
      'Microsoft Learn',
      'https://learn.microsoft.com/en-us/training/paths/get-started-querying-with-transact-sql/',
      'Course',
      ['SQL', 'Databases']),
  LearningOption(
      'Power BI Data Analyst Associate',
      'Microsoft Learn',
      'https://learn.microsoft.com/en-us/credentials/certifications/data-analyst-associate/',
      'Certification',
      ['Power BI']),
  LearningOption(
      'AWS Certified Cloud Practitioner',
      'AWS',
      'https://aws.amazon.com/certification/certified-cloud-practitioner/',
      'Certification',
      ['AWS', 'Cloud Computing']),
  LearningOption(
      'Azure Fundamentals',
      'Microsoft Learn',
      'https://learn.microsoft.com/en-us/credentials/certifications/azure-fundamentals/',
      'Certification',
      ['Azure', 'Cloud Computing']),
  LearningOption(
      'Machine Learning Crash Course',
      'Google for Developers',
      'https://developers.google.com/machine-learning/crash-course',
      'Course',
      ['Machine Learning', 'Statistics', 'TensorFlow', 'Scikit-Learn']),
  LearningOption('Learn Docker by doing', 'Docker',
      'https://docs.docker.com/learn/', 'Course', ['Docker', 'Kubernetes']),
  LearningOption(
      'Learn web development',
      'MDN',
      'https://developer.mozilla.org/en-US/docs/Learn_web_development',
      'Course',
      ['HTML', 'CSS', 'JavaScript', 'React']),
  LearningOption('Learn Flutter', 'Flutter', 'https://docs.flutter.dev/learn',
      'Course', ['Dart', 'Flutter']),
  LearningOption('GitHub Skills', 'GitHub', 'https://skills.github.com/',
      'Course', ['Git', 'GitHub', 'CI/CD']),
  LearningOption('Find current courses and exams', 'SWAYAM',
      'https://swayam.gov.in/', 'Directory', []),
  LearningOption('Engineering courses and certification exams', 'NPTEL',
      'https://nptel.ac.in/', 'Directory', []),
  LearningOption('Find a local chapter or event', 'Google Developer Groups',
      'https://gdg.community.dev/', 'Directory', [],
      mode: 'In person'),
];

class CoursesScreen extends StatefulWidget {
  final String userId;
  final String? initialClass;
  final List<String> focus;
  final bool standalone;
  const CoursesScreen(
      {super.key,
      this.initialClass,
      this.userId = '',
      this.focus = const [],
      this.standalone = false});
  @override
  State<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends State<CoursesScreen> {
  String filter = 'All';
  String query = '';
  bool get student => widget.userId.isNotEmpty;
  bool get mentor => selected != null && selected!['role'] != 'Student';
  List<RecordMap> rooms = [];
  RecordMap? selected;
  bool unavailable = false;
  Stream<QuerySnapshot<RecordMap>>? events;
  @override
  void initState() {
    super.initState();
    loadClasses();
  }

  Future<void> loadClasses() async {
    if (!student || FirebaseAuth.instance.currentUser?.emailVerified != true)
      return;
    try {
      final result = await ClassService.list();
      if (!mounted) return;
      rooms = result;
      unavailable = false;
      final code = widget.initialClass ?? selected?['code'];
      choose(rooms.where((c) => c['code'] == code).firstOrNull ??
          (widget.initialClass == null ? rooms.firstOrNull : null));
    } catch (_) {
      if (!mounted) return;
      rooms = [];
      unavailable = true;
      choose(null);
    }
  }

  void choose(RecordMap? c) {
    setState(() {
      selected = c;
      events = c == null
          ? null
          : FirebaseFirestore.instance
              .collection('classrooms')
              .doc(c['code'])
              .collection('campusEvents')
              .where('date', isGreaterThanOrEqualTo: dayStamp(DateTime.now()))
              .orderBy('date')
              .limit(80)
              .snapshots();
    });
  }

  Future<void> open(LearningOption item) async {
    try {
      final uri = postingLink(item.url);
      if (uri != null &&
          await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Could not open the provider page. Check your connection.')));
  }

  void history([LearningOption? item]) {
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => StudentExperienceScreen(
                studentId: widget.userId,
                initialTitle: item?.title,
                initialOrganization: item?.provider,
                initialType: item?.kind,
                initialSkills: item?.skills ?? const [],
                openForm: item != null,
                initialSemester: context
                    .read<StudentProvider>()
                    .profile
                    .currentSemesterNum)));
  }

  @override
  Widget build(BuildContext context) {
    final gaps = widget.focus.isNotEmpty
        ? widget.focus
        : student
            ? context
                    .watch<StudentProvider>()
                    .skillGapAnalysis
                    ?.missingSkills ??
                <String>[]
            : <String>[];
    return Scaffold(
        appBar: widget.standalone
            ? AppBar(title: const Text('Find learning'))
            : null,
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: StreamBuilder<QuerySnapshot<RecordMap>>(
                    key: ValueKey(selected?['code']),
                    stream: events,
                    builder: (context, snapshot) {
                      final items = <LearningOption>[];
                      for (final d in snapshot.data?.docs ??
                          <QueryDocumentSnapshot<RecordMap>>[]) {
                        final row = d.data();
                        final date = closingDate(row['date']);
                        if (date == null ||
                            date.isBefore(DateUtils.dateOnly(DateTime.now())) ||
                            row['active'] != true ||
                            (postingLink(row['url']) == null &&
                                !(row['mode'] == 'In person' &&
                                    row['url'] == ''))) continue;
                        items.add(LearningOption(
                            row['title'],
                            row['provider'],
                            row['url'],
                            row['kind'] ?? 'Workshop',
                            words(row['skills']),
                            mode: row['mode'],
                            place: row['place'],
                            date: date,
                            id: d.id));
                      }
                      final eventCount = items.length;
                      items.addAll(official);
                      final visible = items.where((i) {
                        if (filter != 'All' &&
                            i.kind != filter &&
                            i.mode != filter) return false;
                        return [i.title, i.provider, i.place, ...i.skills]
                            .join(' ')
                            .toLowerCase()
                            .contains(query);
                      }).toList()
                        ..sort((a, b) {
                          final score = b
                              .relevant(gaps)
                              .length
                              .compareTo(a.relevant(gaps).length);
                          if (score != 0) return score;
                          if (a.date != null || b.date != null)
                            return (a.date ?? DateTime(9999))
                                .compareTo(b.date ?? DateTime(9999));
                          final isDirectory = (a.kind == 'Directory' ? 1 : 0) -
                              (b.kind == 'Directory' ? 1 : 0);
                          return isDirectory != 0
                              ? isDirectory
                              : a.title.compareTo(b.title);
                        });
                      return ListView(
                          padding: const EdgeInsets.fromLTRB(18, 18, 18, 34),
                          children: [
                            Text('Learn your next skill',
                                style:
                                    Theme.of(context).textTheme.headlineLarge),
                            const SizedBox(height: 6),
                            Text(gaps.isEmpty
                                ? 'Choose a skill, course or certification.'
                                : 'Prioritised for ${gaps.take(4).join(", ")}.'),
                            if (student)
                              Wrap(spacing: 8, runSpacing: 6, children: [
                                FilledButton.tonalIcon(
                                    icon: const Icon(Icons.notifications_none),
                                    label: const Text('Live opportunities'),
                                    onPressed: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (_) => NotificationCenter(
                                                uid: widget.userId)))),
                                OutlinedButton.icon(
                                    onPressed: () => history(),
                                    icon: const Icon(Icons.history),
                                    label: const Text('Experience history'))
                              ]),
                            if (student)
                              Row(children: [
                                Expanded(
                                    child: rooms.isEmpty
                                        ? Text(unavailable
                                            ? 'Classes unavailable. Try refreshing.'
                                            : 'Join a class for local events and internships.')
                                        : DropdownButton<RecordMap>(
                                            isExpanded: true,
                                            value: selected,
                                            hint: const Text('Choose a class'),
                                            onChanged: choose,
                                            items: [
                                                for (final c in rooms)
                                                  DropdownMenuItem(
                                                      value: c,
                                                      child: Text(c['name'],
                                                          overflow: TextOverflow
                                                              .ellipsis))
                                              ])),
                                IconButton(
                                    tooltip: 'Refresh classes',
                                    onPressed: loadClasses,
                                    icon: const Icon(Icons.refresh))
                              ]),
                            if (mentor)
                              _ReviewListings(
                                  uid: widget.userId, code: selected!['code']),
                            if (selected != null)
                              Align(
                                  alignment: Alignment.centerLeft,
                                  child: FilledButton.icon(
                                      onPressed: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                              builder: (_) => _PublishEvent(
                                                  uid: widget.userId,
                                                  code: selected!["code"],
                                                  suggest: !mentor))),
                                      icon: const Icon(Icons.add),
                                      label: Text(!mentor
                                          ? 'Suggest a local opportunity'
                                          : 'Post an opportunity'))),
                            const SizedBox(height: 12),
                            TextField(
                                onChanged: (v) =>
                                    setState(() => query = keyOf(v)),
                                decoration: const InputDecoration(
                                    prefixIcon: Icon(Icons.search),
                                    hintText: 'Skill, provider or city')),
                            const SizedBox(height: 12),
                            Wrap(spacing: 7, children: [
                              for (final value in [
                                'All',
                                'Course',
                                'Certification',
                                'Workshop',
                                'Hackathon',
                                'Internship',
                                'Online',
                                'In person'
                              ])
                                ChoiceChip(
                                    label: Text(value),
                                    selected: value == filter,
                                    onSelected: (_) =>
                                        setState(() => filter = value))
                            ]),
                            const SizedBox(height: 10),
                            Text(
                                snapshot.hasError
                                    ? 'Class listings unavailable. Showing official provider links.'
                                    : widget.userId.isEmpty
                                        ? 'Sign in for local events and internships.'
                                        : snapshot.hasData && eventCount == 0
                                            ? 'No upcoming local opportunities yet.'
                                            : '',
                                style: Theme.of(context).textTheme.bodySmall),
                            const Text(
                                'Check dates, fees, exam format and availability with the provider. Directories open the current catalogue.',
                                style: TextStyle(fontSize: 12)),
                            if (visible.isEmpty)
                              const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 24),
                                  child: Text(
                                      'No matches here. Clear your search or choose another filter.')),
                            for (final item in visible)
                              Card(
                                  margin: const EdgeInsets.only(top: 14),
                                  child: Padding(
                                      padding: const EdgeInsets.all(18),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                                [
                                                  item.kind,
                                                  item.mode,
                                                  if (item.date != null)
                                                    dayStamp(item.date!),
                                                  if (item.place.isNotEmpty)
                                                    item.place
                                                ].join('  ·  '),
                                                style: const TextStyle(
                                                    color: AppColors.tertiary,
                                                    fontWeight:
                                                        FontWeight.bold)),
                                            const SizedBox(height: 8),
                                            Text(item.title,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleLarge),
                                            Text(item.url.isEmpty
                                                ? item.provider
                                                : '${item.provider}  ·  ${Uri.parse(item.url).host}'),
                                            if (item.skills.isNotEmpty)
                                              Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          top: 10),
                                                  child: Text(item
                                                          .relevant(gaps)
                                                          .isNotEmpty
                                                      ? 'Matches your plan for ${item.relevant(gaps).join(", ")}'
                                                      : 'Related skills · ${item.skills.join(", ")}')),
                                            const SizedBox(height: 12),
                                            Wrap(spacing: 8, children: [
                                              if (student &&
                                                  item.kind != 'Directory' &&
                                                  item.url.isNotEmpty)
                                                OutlinedButton.icon(
                                                    icon: const Icon(Icons
                                                        .notifications_outlined),
                                                    onPressed: () =>
                                                        scheduleCourse(
                                                            context,
                                                            widget.userId,
                                                            item.title,
                                                            item.url,
                                                            item.date),
                                                    label: const Text(
                                                        'Remind me')),
                                              if (item.url.isNotEmpty)
                                                FilledButton.icon(
                                                    onPressed: () => open(item),
                                                    icon: const Icon(
                                                        Icons.north_east,
                                                        size: 16),
                                                    label: Text(
                                                        item.kind == 'Directory'
                                                            ? 'Browse listings'
                                                            : 'View details')),
                                              if (student &&
                                                  item.kind != 'Directory' &&
                                                  (item.date == null ||
                                                      !item.date!.isAfter(
                                                          DateTime.now())))
                                                TextButton(
                                                    onPressed: () =>
                                                        history(item),
                                                    child: const Text(
                                                        'Record completion')),
                                              if (mentor && item.id != null)
                                                TextButton(
                                                    onPressed: () async {
                                                      try {
                                                        await FirebaseFirestore
                                                            .instance
                                                            .collection(
                                                                'classrooms')
                                                            .doc(selected![
                                                                'code'])
                                                            .collection(
                                                                'campusEvents')
                                                            .doc(item.id)
                                                            .update({
                                                          'active': false
                                                        });
                                                      } catch (_) {
                                                        if (context.mounted)
                                                          ScaffoldMessenger.of(
                                                                  context)
                                                              .showSnackBar(
                                                                  const SnackBar(
                                                                      content: Text(
                                                                          'Unable to close listing.')));
                                                      }
                                                    },
                                                    child: const Text(
                                                        'Close listing'))
                                            ])
                                          ])))
                          ]);
                    }))));
  }
}

class _PublishEvent extends StatefulWidget {
  final String uid, code;
  final bool suggest;
  const _PublishEvent(
      {required this.code, required this.uid, required this.suggest});
  @override
  State<_PublishEvent> createState() => _PublishEventState();
}

class _PublishEventState extends State<_PublishEvent> {
  final form = GlobalKey<FormState>();
  final data = <String, String>{};
  DateTime? date;
  bool online = true, busy = false;
  String kind = 'Workshop';
  String? error;
  Widget field(String key, String label) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
          maxLength: key == 'url' ? 900 : 130,
          decoration: InputDecoration(labelText: label, counterText: ''),
          validator: (v) => key == 'url' && !online && (v ?? '').trim().isEmpty
              ? null
              : v == null || v.trim().isEmpty
                  ? 'Required'
                  : key == 'url' && postingLink(v) == null
                      ? 'Enter an https link'
                      : key == 'skills' && unique(v.split(',')).isEmpty
                          ? 'Add a skill'
                          : null,
          onSaved: (v) => data[key] = v!.trim()));
  Future<void> publish() async {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    if (date == null || date!.isBefore(DateUtils.dateOnly(DateTime.now()))) {
      setState(() => error = 'Choose an upcoming date.');
      return;
    }
    setState(() => busy = true);
    try {
      await FirebaseFirestore.instance
          .collection('classrooms')
          .doc(widget.code)
          .collection(widget.suggest ? 'eventSuggestions' : 'campusEvents')
          .add({
        'kind': kind,
        ...data,
        'skills': unique(data['skills']!.split(',').map((s) => s.trim())),
        'place': online ? '' : data['place'],
        'mode': online ? 'Online' : 'In person',
        'createdBy': widget.uid,
        'date': dayStamp(date!),
        'active': true
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(widget.suggest
                ? 'Sent for mentor review.'
                : 'Opportunity published.')));
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted)
        setState(() {
          busy = false;
          error =
              'Unable to publish. Check your class membership and connection.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(widget.suggest
              ? 'Suggest an opportunity'
              : 'Post an opportunity')),
      body: Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Form(
                  key: form,
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(widget.suggest
                                ? 'Class mentors review suggestions before they appear in Learn. For an offline event, a venue and city are enough.'
                                : 'This listing will appear in Learn for this class. Students with class email alerts will be notified. Confirm the date and organiser first.'),
                            const SizedBox(height: 16),
                            DropdownButtonFormField<String>(
                                value: kind,
                                decoration: const InputDecoration(
                                    labelText: 'Opportunity type'),
                                items: const [
                                  DropdownMenuItem(
                                      value: 'Workshop',
                                      child: Text('Workshop')),
                                  DropdownMenuItem(
                                      value: 'Hackathon',
                                      child: Text('Hackathon')),
                                  DropdownMenuItem(
                                      value: 'Internship',
                                      child: Text('Internship')),
                                ],
                                onChanged: busy
                                    ? null
                                    : (v) => setState(() => kind = v ?? kind)),
                            const SizedBox(height: 16),
                            field('title', 'Title'),
                            field('provider', 'Organiser'),
                            field('skills', 'Skills, separated by commas'),
                            field(
                                'url',
                                online
                                    ? 'Registration page (https)'
                                    : 'Registration page (optional)'),
                            SegmentedButton<bool>(
                                segments: const [
                                  ButtonSegment(
                                      value: true, label: Text('Online')),
                                  ButtonSegment(
                                      value: false, label: Text('In person'))
                                ],
                                selected: {
                                  online
                                },
                                onSelectionChanged: (v) =>
                                    setState(() => online = v.first)),
                            const SizedBox(height: 14),
                            if (!online) field('place', 'Venue and city'),
                            OutlinedButton.icon(
                                onPressed: () async {
                                  final now = DateTime.now();
                                  final d = await showDatePicker(
                                      context: context,
                                      initialDate: date ?? now,
                                      firstDate: now,
                                      lastDate: DateTime(now.year + 2));
                                  if (mounted && d != null)
                                    setState(() => date = d);
                                },
                                icon: const Icon(Icons.event),
                                label: Text(date == null
                                    ? (kind == 'Internship'
                                        ? 'Application deadline'
                                        : 'Event date')
                                    : dayStamp(date!))),
                            if (error != null) Text(error!),
                            const SizedBox(height: 18),
                            FilledButton(
                                onPressed: busy ? null : publish,
                                child: Text(busy
                                    ? 'Saving…'
                                    : widget.suggest
                                        ? 'Send for review'
                                        : 'Publish opportunity'))
                          ]))))));
}

class _ReviewListings extends StatefulWidget {
  final String uid, code;
  const _ReviewListings({required this.code, required this.uid});
  @override
  State<_ReviewListings> createState() => _ReviewListingsState();
}

class _ReviewListingsState extends State<_ReviewListings> {
  late final db = FirebaseFirestore.instance;
  late final pending = db
      .collection('classrooms')
      .doc(widget.code)
      .collection('eventSuggestions')
      .orderBy('date')
      .limit(40)
      .snapshots();

  Future<void> decide(DocumentReference<RecordMap> ref, bool approve) async {
    try {
      await db.runTransaction((transaction) async {
        final suggestion = (await transaction.get(ref)).data();
        if (suggestion == null) return;
        if (approve) {
          final date = closingDate(suggestion['date']);
          if (date == null ||
              date.isBefore(DateUtils.dateOnly(DateTime.now()))) {
            throw StateError('Expired');
          }
          transaction.set(
              db
                  .collection('classrooms')
                  .doc(widget.code)
                  .collection('campusEvents')
                  .doc(ref.id),
              {...suggestion, 'createdBy': widget.uid});
        }
        transaction.delete(ref);
      });
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Could not review the opportunity. Check its date and your connection.')));
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<RecordMap>>(
      stream: pending,
      builder: (context, snap) {
        if (snap.hasError)
          return const Text('Student suggestions unavailable.');
        final docs = snap.data?.docs ?? [];
        if (docs.isEmpty) return const SizedBox.shrink();
        return ExpansionTile(
            title: Text('Student suggestions (${docs.length})'),
            children: [
              for (final doc in docs)
                ListTile(
                    title: Text(
                        "${doc.data()['kind'] ?? 'Workshop'} · ${doc['title']}"),
                    subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text([
                            doc['provider'],
                            doc['date'],
                            doc['mode'],
                            doc['place'],
                            ...words(doc['skills'])
                          ].where((s) => s != '').join(' · ')),
                          if (postingLink(doc['url']) case final link?)
                            TextButton(
                                onPressed: () => launchUrl(link,
                                    mode: LaunchMode.externalApplication),
                                child: Text(link.toString())),
                          Wrap(children: [
                            TextButton(
                                onPressed: () => decide(doc.reference, true),
                                child: const Text('Approve & publish')),
                            TextButton(
                                onPressed: () => decide(doc.reference, false),
                                child: const Text('Dismiss')),
                          ])
                        ]))
            ]);
      });
}
