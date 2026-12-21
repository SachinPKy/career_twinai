import '../../services/save_file.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import '../../providers/student_provider.dart';
import 'student_experience_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/opportunity_match.dart';
import '../../services/portfolio_service.dart';

class CertificateLibrary extends StatefulWidget {
  const CertificateLibrary({super.key});
  @override
  State<CertificateLibrary> createState() => _CertificateLibraryState();
}

class _CertificateLibraryState extends State<CertificateLibrary> {
  late Future<List<RecordMap>> _files = PortfolioService.list();
  String? busy;
  void refresh() => setState(() => _files = PortfolioService.list());

  Future<void> open(RecordMap record, {bool download = false}) async {
    setState(() => busy = record['id']);
    try {
      final data = await PortfolioService.file(record['id']);
      if (!mounted) return;
      final pdf = record['mime'] == 'application/pdf';
      if (download) {
        final suffix = pdf
            ? 'pdf'
            : record['mime'] == 'image/png'
                ? 'png'
                : 'jpg';
        await saveBytes(
            mime: record['mime'],
            fileName: 'certificate-${record['id']}.$suffix',
            bytes: data);
      } else {
        await Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => Scaffold(
                      appBar: AppBar(title: Text(record['title'])),
                      body: pdf
                          ? PdfPreview(
                              build: (_) async => data,
                              allowPrinting: false,
                              allowSharing: false,
                              canChangeOrientation: false,
                              canChangePageFormat: false)
                          : Center(
                              child: InteractiveViewer(
                                  maxScale: 5, child: Image.memory(data))),
                    )));
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not open this file. Please retry.')));
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  Future<void> remove(RecordMap record) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Delete the saved file?'),
              content: Text(
                  'This permanently removes the original for “${record['title']}”. The activity stays in your history.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Delete file'))
              ],
            ));
    if (!mounted || confirmed != true) return;
    try {
      await PortfolioService.remove(record['id']);
      if (mounted) refresh();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not delete the file. Please retry.')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('My certificates'), actions: [
        IconButton(
            onPressed: refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh')
      ]),
      body: Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: FutureBuilder<List<RecordMap>>(
                  future: _files,
                  builder: (context, snapshot) {
                    if (snapshot.hasError)
                      return TextButton(
                          onPressed: refresh,
                          child: const Text('Library unavailable · Retry'));
                    if (!snapshot.hasData)
                      return const Center(child: CircularProgressIndicator());
                    final files = snapshot.data!;
                    final used = files.fold<int>(
                        0, (sum, r) => sum + (r['bytes'] as int));
                    return ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          Text(
                              '${(used / 1048576).toStringAsFixed(1)} MB of 100 MB used',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            icon: const Icon(Icons.qr_code_scanner),
                            label: const Text('Add certificate'),
                            onPressed: busy != null
                                ? null
                                : () async {
                                    final uid = context
                                        .read<StudentProvider>()
                                        .profile
                                        .uid;
                                    await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (_) =>
                                                StudentExperienceScreen(
                                                    studentId: uid,
                                                    initialType:
                                                        'CERTIFICATION',
                                                    openForm: true)));
                                    if (mounted) refresh();
                                  },
                          ),
                          const SizedBox(height: 12),
                          if (files.isEmpty)
                            const Text(
                                'Attach a certificate when adding completed work and choose “Keep a private copy”.'),
                          for (final r in files)
                            Card(
                                child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(r['title'],
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleLarge),
                                          const SizedBox(height: 6),
                                          Text(r['report']),
                                          if (busy == r['id'])
                                            const LinearProgressIndicator(),
                                          Wrap(spacing: 6, children: [
                                            TextButton.icon(
                                                onPressed: busy != null
                                                    ? null
                                                    : () => open(r),
                                                icon: const Icon(
                                                    Icons.visibility_outlined),
                                                label: const Text('View')),
                                            TextButton.icon(
                                                onPressed: busy != null
                                                    ? null
                                                    : () =>
                                                        open(r, download: true),
                                                icon: const Icon(
                                                    Icons.download_outlined),
                                                label: const Text('Download')),
                                            if (postingLink(r['link'])
                                                case final link?)
                                              TextButton(
                                                  onPressed: () => launchUrl(
                                                      link,
                                                      mode: LaunchMode
                                                          .externalApplication),
                                                  child: Text(
                                                      'Open ${link.host}')),
                                            IconButton(
                                                onPressed: busy != null
                                                    ? null
                                                    : () => remove(r),
                                                icon: const Icon(
                                                    Icons.delete_outline),
                                                tooltip: 'Delete file')
                                          ])
                                        ])))
                        ]);
                  }))));
}
