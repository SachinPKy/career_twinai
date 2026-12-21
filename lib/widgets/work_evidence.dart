import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/opportunity_match.dart';

/// A student-selected link is an invitation to review the work, not an endorsement.
class WorkEvidence extends StatelessWidget {
  final Map record;
  const WorkEvidence(this.record, {super.key});

  @override
  Widget build(BuildContext context) {
    final link = postingLink(record['workUrl']);
    final outcome = record['outcome']?.toString().trim() ?? '';
    final meta = [
      if (record['duration'] != null)
        '${record["duration"]} ${record["durationUnit"] ?? ""}',
      ...words(record['skillsEarned']),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(['Student reported', ...meta].join(' · '),
          style: Theme.of(context).textTheme.bodySmall),
      if (outcome.isNotEmpty)
        Text(outcome, style: Theme.of(context).textTheme.bodyMedium),
      if (link != null)
        TextButton.icon(
            icon: const Icon(Icons.open_in_new, size: 16),
            label:
                Text('Review on ${link.host}', overflow: TextOverflow.ellipsis),
            onPressed: () async {
              try {
                if (await launchUrl(link, mode: LaunchMode.externalApplication))
                  return;
              } catch (_) {}
              if (context.mounted)
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Could not open the work link.')));
            }),
    ]);
  }
}
