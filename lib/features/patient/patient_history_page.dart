import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../shared/firestore_service.dart';

class PatientHistoryPage extends StatelessWidget {
  const PatientHistoryPage({super.key});

  String _fmtAction(String a) {
    if (a == 'taken') return 'Taken';
    if (a == 'skipped') return 'Skipped';
    return a;
  }

  IconData _iconFor(String a) {
    if (a == 'taken') return Icons.check_circle_outline;
    if (a == 'skipped') return Icons.remove_circle_outline;
    return Icons.info_outline;
  }

  @override
  Widget build(BuildContext context) {
    final svc = FirestoreService.instance;

    return Scaffold(
      appBar: AppBar(title: const Text('Medication History')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: svc.myMedLogs(limit: 200),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return Center(child: Text('Error: ${snap.error}'));
              }

              final docs = snap.data?.docs ?? [];
              if (docs.isEmpty) {
                return const Center(
                  child: Text(
                    'No history yet.\n\nWhen you mark “Taken” or “Skipped”, it will appear here.',
                    textAlign: TextAlign.center,
                  ),
                );
              }

              return ListView.separated(
                itemCount: docs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final d = docs[i].data();
                  final action = (d['action'] ?? '').toString();
                  final medName = (d['medName'] ?? '').toString();
                  final dosage = (d['dosage'] ?? '').toString();
                  final hhmm = (d['hhmm'] ?? '').toString();
                  final note = (d['note'] ?? '').toString();

                  final createdAt = d['createdAt'];
                  String whenText = '';
                  if (createdAt is Timestamp) {
                    final dt = createdAt.toDate();
                    whenText = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
                        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                  }

                  return Card(
                    child: ListTile(
                      leading: Icon(_iconFor(action)),
                      title: Text(
                        '$medName${dosage.isNotEmpty ? " • $dosage" : ""}',
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text('${_fmtAction(action)}${hhmm.isNotEmpty ? " • $hhmm" : ""}'),
                          if (whenText.isNotEmpty) Text('Time: $whenText'),
                          if (note.isNotEmpty) Text('Note: $note'),
                        ],
                      ),
                      isThreeLine: true,
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
