import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/alert_service.dart';
import '../../services/opportunity_match.dart';
import '../../theme/app_theme.dart';
import '../courses/reminders.dart';

const _topics = {
  'external': 'Public websites',
  'classes': 'My classes',
  'reminders': 'Study reminders',
};

String _seenKey(String uid) => 'careertwin.alerts.seen.$uid';
double _epoch() => DateTime.now().millisecondsSinceEpoch / 1000;
double _stamp(RecordMap row) => (row['firstSeen'] as num?)?.toDouble() ?? 0;
DateTime _date(double time) =>
    DateTime.fromMillisecondsSinceEpoch((time * 1000).round());

bool isNewAlert(RecordMap row, double seen, double now) =>
    _stamp(row) > seen && _stamp(row) <= now;

class AlertBell extends StatefulWidget {
  final String uid;
  const AlertBell({super.key, required this.uid});
  @override
  State<AlertBell> createState() => _AlertBellState();
}

class _AlertBellState extends State<AlertBell> with WidgetsBindingObserver {
  bool unread = false, opened = false;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (kIsWeb)
      AlertService.listen((action) {
        if (!mounted) return;
        if (action == 'open') {
          open();
        } else {
          setState(() => unread = true);
        }
      });
    check();
    timer = Timer.periodic(const Duration(minutes: 15), (_) => check());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  Future<void> check() async {
    if (opened) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _seenKey(widget.uid);
      final last = prefs.getDouble(key);
      if (last == null) {
        await prefs.setDouble(key, _epoch());
        return;
      }
      final result = await AlertService.request('');
      if (!mounted || opened) return;
      final now = (result['asOf'] as num).toDouble();
      setState(() => unread = (result['items'] as List)
          .cast<RecordMap>()
          .any((r) => isNewAlert(r, last, now)));
    } catch (_) {
      // The centre offers a retry without blocking navigation.
    }
  }

  Future<void> open() async {
    if (opened || !mounted) return;
    opened = true;
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => NotificationCenter(uid: widget.uid)));
    opened = false;
    if (mounted) setState(() => unread = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (kIsWeb) AlertService.listen(null);
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
      tooltip: 'Notifications',
      onPressed: open,
      icon: Badge(
          isLabelVisible: unread,
          child: const Icon(Icons.notifications_none_rounded)));
}

class NotificationCenter extends StatefulWidget {
  final String uid;
  final bool openEmail;
  const NotificationCenter(
      {super.key, required this.uid, this.openEmail = false});
  @override
  State<NotificationCenter> createState() => _NotificationCenterState();
}

class _NotificationCenterState extends State<NotificationCenter> {
  RecordMap? feed;
  String? error, notice;
  String permission = 'loading';
  bool loading = false, busy = false;
  Set<String> enabled = {}, choices = {};
  double? previous;
  Timer? refresh;
  @override
  void initState() {
    super.initState();
    load();
    refresh = Timer.periodic(const Duration(minutes: 5), (_) => load());
  }

  @override
  void dispose() {
    refresh?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    if (loading || busy) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _seenKey(widget.uid);
      previous ??= prefs.getDouble(key) ?? _epoch();
      final result = await AlertService.request('');
      if (!mounted) return;
      await prefs.setDouble(key, (result['asOf'] as num).toDouble());
      if (!mounted) return;
      setState(() => feed = result);
      await settings();
    } catch (e) {
      if (mounted)
        setState(() => error = e is StateError
            ? e.message
            : 'Could not load notifications. Check your connection and retry.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> settings() async {
    try {
      final state = await AlertService.status();
      if (!mounted) return;
      setState(() {
        permission = state['permission'];
        enabled = words(state['topics']).toSet();
        choices = enabled.isNotEmpty
            ? {...enabled}
            : {
                'external',
                if (feed?['verified'] == true) 'classes',
                'reminders'
              };
      });
    } catch (_) {
      if (mounted) setState(() => permission = 'error');
    }
  }

  Future<void> act(String action) async {
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      if (action == 'test') {
        await AlertService.test();
      } else if (action == 'off') {
        await AlertService.disable();
      } else {
        await AlertService.save(feed!['publicKey'], choices);
      }
      if (mounted)
        setState(() => notice = switch (action) {
              'test' =>
                'Test sent. Check your browser or system notifications.',
              'off' => 'Browser alerts are off on this device.',
              _ =>
                'Preferences saved. You’ll receive new alerts on this browser.'
            });
    } catch (e) {
      if (mounted)
        setState(() => notice = e is StateError
            ? e.message
            : 'Could not update browser alerts. Try again.');
    } finally {
      if (mounted) await settings();
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = (feed?['items'] as List? ?? []).cast<RecordMap>();
    final unavailable = words(feed?['unavailable']);
    final verified = feed?['verified'] == true;
    final on = enabled.isNotEmpty;
    final supported =
        feed?['publicKey'] != '' && ['default', 'granted'].contains(permission);
    final blocked = busy || loading;
    return Scaffold(
        appBar: AppBar(title: const Text('Notifications'), actions: [
          IconButton(
              tooltip: 'Refresh notifications',
              onPressed: blocked ? null : load,
              icon: const Icon(Icons.refresh))
        ]),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
                    children: [
                      if (loading || busy) const LinearProgressIndicator(),
                      if (error != null)
                        Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(error!)),
                      if (feed != null) ...[
                        if (widget.openEmail)
                          EmailOptions(feed: feed!, expanded: true),
                        Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                                color: const Color(0xffe4f2ea),
                                borderRadius: BorderRadius.circular(20)),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(children: [
                                    Icon(
                                        on
                                            ? Icons
                                                .notifications_active_outlined
                                            : Icons.notifications_outlined,
                                        color: AppColors.tertiary),
                                    const SizedBox(width: 10),
                                    Expanded(
                                        child: Text(
                                            on
                                                ? 'Browser alerts on'
                                                : 'Browser alerts',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge))
                                  ]),
                                  const SizedBox(height: 8),
                                  Text(feed?['publicKey'] == ''
                                      ? 'Browser push is disabled on this server.'
                                      : switch (permission) {
                                          'loading' => 'Checking this browser…',
                                          'unsupported' =>
                                            'Use a compatible browser on HTTPS or localhost. You can still browse listings here.',
                                          'denied' =>
                                            'Allow notifications in your browser’s site settings and refresh this page.',
                                          'error' =>
                                            'Could not check browser notifications. Refresh or try another browser.',
                                          _ =>
                                            'Get alerts even with this tab closed while the CareerTwin server is online. Signing out turns them off here.'
                                        }),
                                  if (supported) ...[
                                    const SizedBox(height: 8),
                                    for (final topic in _topics.keys)
                                      CheckboxListTile(
                                          contentPadding: EdgeInsets.zero,
                                          dense: true,
                                          controlAffinity:
                                              ListTileControlAffinity.leading,
                                          value: choices.contains(topic),
                                          title: Text(_topics[topic]!),
                                          subtitle: topic == 'classes' &&
                                                  !verified
                                              ? const Text(
                                                  'Verify your email in Classes first.')
                                              : null,
                                          onChanged: blocked ||
                                                  topic == 'classes' &&
                                                      !verified
                                              ? null
                                              : (v) => setState(() {
                                                    if (v == true) {
                                                      choices.add(topic);
                                                    } else {
                                                      choices.remove(topic);
                                                    }
                                                  })),
                                    Wrap(spacing: 10, runSpacing: 6, children: [
                                      FilledButton(
                                          onPressed: blocked ||
                                                  choices.isEmpty ||
                                                  setEquals(enabled, choices)
                                              ? null
                                              : () => act('save'),
                                          child: Text(on
                                              ? 'Save preferences'
                                              : 'Enable browser alerts')),
                                      if (on) ...[
                                        OutlinedButton(
                                            onPressed: blocked
                                                ? null
                                                : () => act('test'),
                                            child: const Text('Send test')),
                                        TextButton(
                                            onPressed: blocked
                                                ? null
                                                : () => act('off'),
                                            child: const Text('Turn off'))
                                      ]
                                    ]),
                                  ],
                                  if (notice != null)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Text(notice!))
                                ])),
                        if (!widget.openEmail) EmailOptions(feed: feed!),
                        const SizedBox(height: 20),
                        Text('Opportunities and reminders',
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 6),
                        const Text(
                            'Public feeds are checked hourly. Confirm eligibility and availability on the organiser’s website.'),
                        if (unavailable.isNotEmpty)
                          Text('Unavailable · ${unavailable.join(", ")}',
                              style: const TextStyle(color: AppColors.primary)),
                        AlertList(
                            rows: rows,
                            previous: previous ?? 0,
                            uid: widget.uid,
                            onRemind: (row) async {
                              final date = DateTime.tryParse(row['date'] ?? '');
                              await scheduleCourse(context, widget.uid,
                                  row['title'], row['url'], date);
                              if (mounted) await load();
                            })
                      ]
                    ]))));
  }
}

class AlertList extends StatefulWidget {
  final List<RecordMap> rows;
  final double previous;
  final String uid;
  final ValueChanged<RecordMap> onRemind;
  const AlertList(
      {super.key,
      required this.rows,
      required this.uid,
      required this.previous,
      required this.onRemind});
  @override
  State<AlertList> createState() => _AlertListState();
}

class _AlertListState extends State<AlertList> {
  String selected = 'All', query = '';
  @override
  Widget build(BuildContext context) {
    final now = _epoch();
    final items = widget.rows
        .where((r) =>
            (selected == 'All' ||
                r['kind'] == selected ||
                selected == 'My classes' && r['topic'] == 'classes') &&
            keyOf([r['title'], r['provider'], r['source'], r['place']]
                    .join(' '))
                .contains(query))
        .toList()
      ..sort((a, b) {
        final recent = (isNewAlert(b, widget.previous, now) ? 1 : 0) -
            (isNewAlert(a, widget.previous, now) ? 1 : 0);
        if (recent != 0) return recent;
        if (a['topic'] == 'reminders' && b['topic'] == 'reminders')
          return _stamp(a).compareTo(_stamp(b));
        if (a['topic'] == 'reminders') return -1;
        if (b['topic'] == 'reminders') return 1;
        final byDate = (a['date'] == '' ? '9999' : a['date'] as String)
            .compareTo(b['date'] == '' ? '9999' : b['date']);
        return byDate != 0
            ? byDate
            : a['title'].toString().compareTo(b['title']);
      });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 14),
      TextField(
          decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search by title, place or organiser'),
          onChanged: (s) => setState(() => query = keyOf(s))),
      const SizedBox(height: 10),
      Wrap(spacing: 6, children: [
        for (final f in [
          'All',
          'Internship',
          'Workshop',
          'Hackathon',
          'My classes',
          'Reminder'
        ])
          ChoiceChip(
              showCheckmark: false,
              label: Text(f),
              selected: selected == f,
              onSelected: (_) => setState(() => selected = f))
      ]),
      const SizedBox(height: 8),
      if (items.isEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(query.isNotEmpty
                ? 'No results. Try a different search.'
                : switch (selected) {
                    'Reminder' =>
                      'Select Remind me on a course or listing to schedule an alert.',
                    'My classes' =>
                      'Join a class to receive opportunities posted by your mentors.',
                    _ =>
                      'No current listings here. Check again after the next update.'
                  })),
      for (final row in items) _tile(context, row, now)
    ]);
  }

  Widget _tile(BuildContext context, RecordMap row, double now) {
    final url = postingLink(row['url']);
    final due = row['topic'] == 'reminders' ? _date(_stamp(row)) : null;
    final until = DateTime.tryParse(row['until'] ?? '')?.toLocal();
    final checked = (row['checked'] as num?)?.toDouble();
    String time(DateTime date) =>
        '${dayStamp(date)} · ${TimeOfDay.fromDateTime(date).format(context)}';
    final when = due != null
        ? '${due.isBefore(DateTime.now()) ? "Due" : "Scheduled"} · ${time(due)}'
        : until != null
            ? 'Deadline · ${time(until)}'
            : (row['date'] ?? '') != ''
                ? '${row["dateLabel"]} · ${row["date"]}'
                : 'Check the closing date with the organiser';
    final source =
        row['topic'] == 'classes' ? 'Class · ${row["source"]}' : row['source'];
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  [
                    if (isNewAlert(row, widget.previous, now)) 'New',
                    row['kind'],
                    if (source != null && source != row['provider']) source
                  ].join(' · '),
                  style: const TextStyle(
                      color: AppColors.tertiary, fontWeight: FontWeight.w700)),
              const SizedBox(height: 5),
              Text(row['title'],
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
              Text([row['provider'], row['place']]
                  .whereType<String>()
                  .where((s) => s.isNotEmpty)
                  .toSet()
                  .join(' · ')),
              const SizedBox(height: 6),
              Text(when),
              if (checked != null)
                Text('Checked ${time(_date(checked))}',
                    style: Theme.of(context).textTheme.bodySmall),
              if (url != null) ...[
                Text(url.host, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 5, children: [
                  FilledButton.tonalIcon(
                      icon: const Icon(Icons.open_in_new, size: 17),
                      label: Text(due == null ? 'View listing' : 'Open'),
                      onPressed: () async {
                        try {
                          if (await launchUrl(url,
                              mode: LaunchMode.externalApplication)) return;
                        } catch (_) {}
                        if (context.mounted)
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content:
                                      Text('Could not open this website.')));
                      }),
                  if (due == null)
                    TextButton.icon(
                        icon: const Icon(Icons.alarm_add, size: 17),
                        label: const Text('Remind me'),
                        onPressed: () => widget.onRemind(row))
                ])
              ]
            ])));
  }
}

class EmailOptions extends StatefulWidget {
  final RecordMap feed;
  final bool expanded;
  const EmailOptions({super.key, required this.feed, this.expanded = false});
  @override
  State<EmailOptions> createState() => _EmailOptionsState();
}

class _EmailOptionsState extends State<EmailOptions> {
  late Set<String> saved = words(widget.feed['emailTopics']).toSet();
  late Set<String> selected = {...saved};
  late int savedMinute = widget.feed['taskMinute'] as int? ?? 19 * 60;
  late int minute = savedMinute;
  int get offset => DateTime.now().timeZoneOffset.inMinutes;
  late int savedOffset = widget.feed['taskOffset'] as int? ?? offset;
  bool get unchanged =>
      setEquals(saved, selected) &&
      (!selected.contains('tasks') ||
          (savedMinute == minute && savedOffset == offset));
  String? status;
  bool busy = false;
  Future<void> submit(bool test) async {
    setState(() => busy = true);
    try {
      if (test) {
        await AlertService.request('/email/test', 'POST');
        status = 'Test submitted. Check your inbox and spam folder.';
      } else {
        final r = await AlertService.request('/email', 'PUT', {
          'topics': selected.toList(),
          'taskMinute': minute,
          'taskOffset': offset
        });
        savedMinute = minute;
        savedOffset = offset;
        saved = words(r['topics']).toSet();
        status = saved.isEmpty
            ? 'Email notifications are off.'
            : 'Email preferences saved.';
      }
    } catch (e) {
      status =
          e is StateError ? e.message : 'Could not update email. Try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final verified = widget.feed['verified'] == true;
    final ready = widget.feed['emailReady'] == true;
    return Card(
        margin: const EdgeInsets.only(top: 12),
        child: ExpansionTile(
            initiallyExpanded: widget.expanded,
            leading: const Icon(Icons.mail_outline),
            title: const Text('Email alerts'),
            subtitle: Text(!verified
                ? 'Verify your email in Classes first.'
                : !ready
                    ? 'Waiting for the app mailbox'
                    : saved.isEmpty
                        ? 'Off'
                        : 'On · ${widget.feed["email"]}'),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            children: [
              if (verified)
                Text(
                    'Send to ${widget.feed["email"]}. Your messages stay inside CareerTwin. These alerts stay on after sign-out.'),
              if (!ready)
                const Text(
                    'You can save preferences now. Delivery starts once the mailbox is connected.'),
              for (final item in {
                'messages': 'Mentor messages',
                ..._topics,
                'tasks': 'Unfinished tasks'
              }.entries)
                CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.value),
                    subtitle: item.key == 'classes'
                        ? const Text(
                            'Jobs and events published or approved by your mentors.')
                        : null,
                    value: selected.contains(item.key),
                    onChanged: busy || !verified
                        ? null
                        : (on) => setState(() {
                              if (on == true) {
                                selected.add(item.key);
                              } else {
                                selected.remove(item.key);
                              }
                            })),
              if (selected.contains('tasks')) ...[
                const Text(
                    'One email per day for unfinished tasks you add to today’s checklist. Completed tasks and automatic suggestions are skipped.'),
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.schedule_outlined),
                    title: Text(
                        TimeOfDay(hour: minute ~/ 60, minute: minute % 60)
                            .format(context)),
                    subtitle: Text(savedOffset == offset
                        ? 'Local time · ${DateTime.now().timeZoneName}'
                        : 'Time zone changed. Save to use local time.'),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: busy || !verified
                        ? null
                        : () async {
                            final picked = await showTimePicker(
                                context: context,
                                initialTime: TimeOfDay(
                                    hour: minute ~/ 60, minute: minute % 60));
                            if (picked != null && mounted)
                              setState(() =>
                                  minute = picked.hour * 60 + picked.minute);
                          })
              ],
              Wrap(spacing: 8, children: [
                FilledButton(
                    onPressed: busy || !verified || unchanged
                        ? null
                        : () => submit(false),
                    child: const Text('Save email preferences')),
                if (ready && saved.isNotEmpty && verified)
                  OutlinedButton(
                      onPressed: busy ? null : () => submit(true),
                      child: const Text('Send test email')),
                if (saved.isNotEmpty)
                  TextButton(
                      onPressed: busy
                          ? null
                          : () {
                              selected.clear();
                              submit(false);
                            },
                      child: const Text('Turn off email'))
              ]),
              if (status != null) Text(status!)
            ]));
  }
}
