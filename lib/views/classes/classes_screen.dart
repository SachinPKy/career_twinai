import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/class_service.dart';
import '../../services/opportunity_match.dart';
import '../../theme/app_theme.dart';
import '../courses/courses_screen.dart';
import 'people_screen.dart';

Future<String?> ask(
    BuildContext context, String title, String label, String action,
    {int length = 90, String? help, bool multiline = false}) async {
  String value = '';
  return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
              title: Text(title),
              scrollable: true,
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                if (help != null)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(help)),
                TextField(
                    autofocus: true,
                    maxLength: length,
                    maxLines: multiline ? 5 : 1,
                    textCapitalization: length == 10
                        ? TextCapitalization.characters
                        : TextCapitalization.none,
                    keyboardType: multiline
                        ? TextInputType.multiline
                        : length == 254
                            ? TextInputType.emailAddress
                            : TextInputType.text,
                    onChanged: (v) => value = v.trim(),
                    decoration: InputDecoration(labelText: label))
              ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () {
                      if (value.isNotEmpty) Navigator.pop(ctx, value);
                    },
                    child: Text(action))
              ]));
}

Future<bool> confirm(BuildContext context, String title, String message,
        String action) async =>
    await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                scrollable: true,
                title: Text(title),
                content: Text(message),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(action))
                ])) ??
    false;

String classError(Object e) => e is StateError
    ? e.message
    : e is FirebaseAuthException
        ? 'Could not verify your email. Check your inbox or try again later.'
        : 'Could not connect to CareerTwin. Check your connection and try again.';

String mentors(RecordMap c) =>
    'Mentor1 · ${c["mentor1"]}${c["mentor2"] == "" ? "" : "\nMentor2 · ${c["mentor2"]}"}';

class ClassesScreen extends StatefulWidget {
  const ClassesScreen({super.key});
  @override
  State<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends State<ClassesScreen> {
  List<RecordMap> rooms = [];
  bool busy = false, verified = false;
  String? error;
  User get user => FirebaseAuth.instance.currentUser!;

  @override
  void initState() {
    super.initState();
    run(load);
  }

  Future<void> run(Future<void> Function() job) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await job();
    } catch (e) {
      error = classError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() async {
    rooms = [];
    verified = user.emailVerified;
    if (verified) rooms = await ClassService.list();
  }

  void toast(String message) {
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> refreshVerification() async {
    await user.reload();
    await user.getIdToken(true);
    await load();
    if (!verified) toast('Open the link in your verification email first.');
  }

  Future<void> create() async {
    final name = await ask(context, 'Create a class', 'Class name', 'Create',
        help:
            'You will be Mentor1. Share the class code with people you want to join as students.');
    if (name == null) return;
    final room = await ClassService.create(name);
    await load();
    if (mounted) await copy(room);
  }

  Future<void> copy(RecordMap c) async {
    if (!await confirm(
        context,
        c['name'],
        'Student join code\n\n${c["code"]}\n\nAnyone with this code and a verified account can join as a student.',
        'Copy code')) return;
    await Clipboard.setData(ClipboardData(text: c['code']));
    toast('Class code copied');
  }

  Future<void> join() async {
    final code =
        await ask(context, 'Join a class', 'Class code', 'Preview', length: 10);
    if (code == null) return;
    final c = await ClassService.join(code);
    if (!mounted ||
        !await confirm(
            context,
            'Join ${c["name"]}?',
            '${mentors(c)}\n\nAs a student, you share your name, email, academic details, goals, skills, readiness, links and activity history. Both mentors can view and download this record and send you messages. Mentor1 can add or replace Mentor2 later.\n\nCertificate files and private plans stay private. Leaving stops future access through this class. Existing downloads remain with the mentors.',
            'Join and share')) return;
    await ClassService.join(code, confirm: true);
    await load();
    toast('Joined ${c["name"]}');
  }

  Future<void> changeMentor(RecordMap c) async {
    final adding = c['mentor2'] == '';
    final email = adding
        ? await ask(context, 'Add Mentor2', 'Verified email', 'Continue',
            length: 254,
            help:
                'Use the email of someone who has already signed in to CareerTwin. They must not be a student in this class.')
        : null;
    if (adding && email == null) return;
    if (!mounted ||
        !await confirm(
            context,
            adding ? 'Share class records?' : 'Remove Mentor2?',
            adding
                ? '$email will be able to view and download every student record in ${c["name"]}, post opportunities and send messages.'
                : '${c["mentor2"]} will lose access through ${c["name"]}. Existing downloads cannot be recalled.',
            adding ? 'Add Mentor2' : 'Remove')) return;
    await ClassService.mentor(c['code'], email);
    await load();
  }

  Future<void> leave(RecordMap c) async {
    if (!await confirm(
        context,
        'Leave ${c["name"]}?',
        'You will lose access to this class. New profile changes will no longer be shared through it.',
        'Leave class')) return;
    await ClassService.remove(c['code'], user.uid);
    await load();
  }

  Future<void> showPeople([RecordMap? c]) async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => PeopleScreen(room: c)));
    if (mounted) await run(load);
  }

  Widget room(RecordMap c) {
    final owner = c['role'] == 'Mentor1', admin = c['role'] != 'Student';
    return Card(
        margin: const EdgeInsets.only(bottom: 14),
        child: Padding(
            padding: const EdgeInsets.all(18),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  '${c["role"]}  ·  ${c["count"]} ${c["count"] == 1 ? "student" : "students"}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, color: AppColors.tertiary)),
              const SizedBox(height: 6),
              Text(c['name'], style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(mentors(c)),
              if (!admin)
                const Text(
                    'Your career record is shared with the class mentors.'),
              const Divider(height: 24),
              Wrap(spacing: 8, runSpacing: 6, children: [
                if (admin)
                  FilledButton.tonalIcon(
                      onPressed: () => showPeople(c),
                      icon: const Icon(Icons.groups_outlined),
                      label: const Text('Students')),
                if (owner)
                  OutlinedButton.icon(
                      onPressed: () => run(() => copy(c)),
                      icon: const Icon(Icons.copy_outlined, size: 16),
                      label: Text(c['code'])),
                OutlinedButton(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => CoursesScreen(
                                userId: user.uid,
                                standalone: true,
                                initialClass: c['code']))),
                    child: const Text('Opportunities')),
                if (owner)
                  TextButton(
                      onPressed: () => run(() => changeMentor(c)),
                      child: Text(c['mentor2'] == ''
                          ? 'Add Mentor2'
                          : 'Remove Mentor2'))
                else
                  TextButton(
                      onPressed: () => run(() => leave(c)),
                      child: const Text('Leave class'))
              ])
            ])));
  }

  @override
  Widget build(BuildContext context) {
    final managed = rooms.where((r) => r['role'] != 'Student').length;
    return Scaffold(
        appBar: AppBar(title: const Text('Classes'), actions: [
          IconButton(
              onPressed: busy
                  ? null
                  : () => run(verified ? load : refreshVerification),
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh classes')
        ]),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: AbsorbPointer(
                    absorbing: busy,
                    child:
                        ListView(padding: const EdgeInsets.all(18), children: [
                      if (busy) const LinearProgressIndicator(),
                      if (error != null)
                        Card(
                            child: ListTile(
                                title: Text(error!),
                                trailing: TextButton(
                                    onPressed: () => run(load),
                                    child: const Text('Retry')))),
                      if (!verified) ...[
                        const SizedBox(height: 24),
                        Text('Verify your email',
                            style: Theme.of(context).textTheme.headlineSmall),
                        const SizedBox(height: 12),
                        Text(
                            'Open the link sent to ${user.email} before joining or creating a class. If you signed up earlier, you can request a new link.'),
                        const SizedBox(height: 18),
                        Wrap(spacing: 10, children: [
                          FilledButton(
                              onPressed: () => run(refreshVerification),
                              child: const Text('I’ve verified my email')),
                          TextButton(
                              onPressed: () => run(() async {
                                    await user.sendEmailVerification();
                                    toast('Verification email sent.');
                                  }),
                              child: const Text('Send verification email'))
                        ])
                      ] else ...[
                        Text('Your classes',
                            style: Theme.of(context).textTheme.headlineMedium),
                        const SizedBox(height: 10),
                        Wrap(spacing: 10, runSpacing: 8, children: [
                          FilledButton.icon(
                              onPressed: () => run(join),
                              icon: const Icon(Icons.login),
                              label: const Text('Join class')),
                          OutlinedButton.icon(
                              onPressed: () => run(create),
                              icon: const Icon(Icons.add),
                              label: const Text('Create class'))
                        ]),
                        const SizedBox(height: 22),
                        if (managed > 0) ...[
                          Container(
                              decoration: BoxDecoration(
                                  color: AppColors.tertiary,
                                  borderRadius: BorderRadius.circular(18)),
                              child: ListTile(
                                  contentPadding: const EdgeInsets.all(16),
                                  textColor: Colors.white,
                                  iconColor: Colors.white,
                                  title: const Text('All students',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 20)),
                                  subtitle: Text(
                                      'Compare skills across $managed ${managed == 1 ? "class" : "classes"} you manage. Each person appears once.'),
                                  trailing: const Icon(Icons.arrow_forward),
                                  onTap: () => showPeople())),
                          const SizedBox(height: 16)
                        ],
                        if (rooms.isEmpty && !busy && error == null)
                          const Card(
                              child: Padding(
                                  padding: EdgeInsets.all(20),
                                  child: Text(
                                      'Have a class code? Join to share your career record with your mentors.\n\nLeading a group? Create a class to become Mentor1. You can add one Mentor2 by email.'))),
                        ...rooms.map(room)
                      ]
                    ])))));
  }
}
