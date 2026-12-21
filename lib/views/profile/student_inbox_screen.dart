import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/student_provider.dart';
import '../../services/student_records_service.dart';
import '../../theme/app_theme.dart';

class StudentInboxScreen extends StatelessWidget {
  const StudentInboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final studentId = context.watch<StudentProvider>().profile.uid;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Messages')),
      body: studentId.isEmpty
          ? const Center(child: Text('Sign in to view your messages.'))
          : StreamBuilder<List<Map<String, dynamic>>>(
              stream: StudentRecordsService().watchInbox(studentId),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                      child: Text('Messages could not be loaded.'));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final messages = snapshot.data!;
                if (messages.isEmpty) {
                  return const Center(child: Text('No messages yet.'));
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(message['fromName']?.toString() ?? 'Mentor',
                                style: Theme.of(context).textTheme.titleMedium),
                            Text(
                                [
                                  if (['Mentor1', 'Mentor2']
                                      .contains(message['fromRole']))
                                    message['fromRole']
                                  else
                                    'Mentor',
                                  if (message['className'] != null)
                                    message['className']
                                ].join(' · '),
                                style: Theme.of(context).textTheme.labelSmall),
                            const SizedBox(height: 10),
                            Text(message['text']?.toString() ?? ''),
                            const SizedBox(height: 8),
                            Text(message['sentAt']?.toString() ?? '',
                                style: Theme.of(context).textTheme.labelSmall),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
