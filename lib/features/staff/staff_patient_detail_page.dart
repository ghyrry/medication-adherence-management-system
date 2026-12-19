import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../shared/firestore_service.dart';

class StaffPatientDetailPage extends StatelessWidget {
  const StaffPatientDetailPage({super.key, required this.patientUid});

  final String patientUid;

  void _toast(BuildContext context, String m) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _editPatient(BuildContext context, Map<String, dynamic> data) async {
    final nameCtrl = TextEditingController(text: (data['name'] ?? '').toString());
    final icCtrl = TextEditingController(text: (data['ic'] ?? '').toString());

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Patient'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Name')),
            const SizedBox(height: 10),
            TextField(controller: icCtrl, decoration: const InputDecoration(labelText: 'IC (12 digits)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );

    if (ok != true) return;

    await FirestoreService.instance.updatePatientProfile(
      patientUid: patientUid,
      name: nameCtrl.text.trim(),
      emailValue: (data['email'] ?? '').toString(),
      icDigits: icCtrl.text.trim(),
    );

    if (context.mounted) _toast(context, 'Patient updated ✅');
  }

  Future<void> _disablePatient(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Disable Patient'),
        content: const Text(
          'This will disable the patient account (recommended safe delete).\n\nThey will no longer be allowed to use the app.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton.tonal(onPressed: () => Navigator.pop(ctx, true), child: const Text('Disable')),
        ],
      ),
    );

    if (ok != true) return;
    await FirestoreService.instance.deactivatePatient(patientUid: patientUid);
    if (context.mounted) _toast(context, 'Patient disabled ✅');
  }

  @override
  Widget build(BuildContext context) {
    final svc = FirestoreService.instance;

    return Scaffold(
      appBar: AppBar(title: const Text('Patient Detail')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: svc.streamUser(patientUid),
          builder: (context, userSnap) {
            if (userSnap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final data = userSnap.data?.data();
            if (data == null) return const Center(child: Text('Patient not found.'));

            final name = (data['name'] ?? '-').toString();
            final email = (data['email'] ?? '-').toString();
            final ic = (data['ic'] ?? '-').toString();
            final disabled = (data['disabled'] ?? false) as bool;

            return ListView(
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 6),
                        Text('Email: $email'),
                        Text('IC: $ic'),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Chip(label: Text(disabled ? 'Disabled' : 'Active')),
                            const Spacer(),
                            FilledButton.tonalIcon(
                              onPressed: () => _editPatient(context, data),
                              icon: const Icon(Icons.edit),
                              label: const Text('Edit'),
                            ),
                            const SizedBox(width: 10),
                            FilledButton.tonalIcon(
                              onPressed: disabled ? null : () => _disablePatient(context),
                              icon: const Icon(Icons.block),
                              label: const Text('Disable'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 14),
                Text('Prescription History', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),

                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: svc.prescriptionsForPatient(patientUid),
                  builder: (context, rxSnap) {
                    if (rxSnap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final docs = rxSnap.data?.docs ?? [];
                    if (docs.isEmpty) {
                      return const Card(
                        child: ListTile(
                          leading: Icon(Icons.info_outline),
                          title: Text('No prescriptions yet.'),
                        ),
                      );
                    }

                    return Column(
                      children: docs.map((d) {
                        final rx = d.data();
                        final rxId = d.id;
                        final status = (rx['status'] ?? 'active').toString();
                        final createdAt = (rx['createdAt'] as Timestamp?)?.toDate();

                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.receipt_long),
                            title: Text('Rx: $rxId'),
                            subtitle: Text(
                              'Status: $status\nCreated: ${createdAt ?? '-'}\nNotes: ${(rx['symptoms'] ?? '').toString()}',
                            ),
                            isThreeLine: true,
                            trailing: PopupMenuButton<String>(
                              onSelected: (v) async {
                                if (v == 'edit') {
                                  context.go('/staff/rx/$rxId/edit');
                                } else if (v == 'delete') {
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text('Delete Prescription'),
                                      content: const Text('This will delete the prescription and all meds under it.'),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
                                      ],
                                    ),
                                  );
                                  if (ok == true) {
                                    await svc.deletePrescription(rxId);
                                    if (context.mounted) _toast(context, 'Deleted ✅');
                                  }
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'edit', child: Text('Edit')),
                                PopupMenuItem(value: 'delete', child: Text('Delete')),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
