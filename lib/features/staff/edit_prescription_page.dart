import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class EditPrescriptionPage extends StatefulWidget {
  final String rxId;
  const EditPrescriptionPage({super.key, required this.rxId});

  @override
  State<EditPrescriptionPage> createState() => _EditPrescriptionPageState();
}

class _EditPrescriptionPageState extends State<EditPrescriptionPage> {
  final _db = FirebaseFirestore.instance;

  bool _saving = false;

  final _symptomsCtrl = TextEditingController();
  String _symptomsLoadedValue = '';
  bool _symptomsLoadedOnce = false;

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  void dispose() {
    _symptomsCtrl.dispose();
    super.dispose();
  }

  DocumentReference<Map<String, dynamic>> get _rxRef =>
      _db.collection('prescriptions').doc(widget.rxId);

  CollectionReference<Map<String, dynamic>> get _medsRef =>
      _rxRef.collection('meds');

  void _close() {
    // ✅ Fix: X button works even if page opened via go()
    if (Navigator.of(context).canPop()) {
      context.pop();
    } else {
      context.go('/staff');
    }
  }

  Future<void> _saveSymptoms() async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      final newText = _symptomsCtrl.text.trim();
      await _rxRef.set({
        'symptoms': newText,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _symptomsLoadedValue = newText;
      _toast('Saved prescription notes ✅');
    } catch (e) {
      _toast('Failed to save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteMed(String medId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete medication?'),
        content: const Text(
          'This will remove the medication from this prescription.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    try {
      await _medsRef.doc(medId).delete();
      _toast('Medication deleted ✅');
    } catch (e) {
      _toast('Delete failed: $e');
    }
  }

  Future<void> _toggleMedActive(String medId, bool active) async {
    try {
      await _medsRef.doc(medId).set({
        'active': active,
        'updatedAt': FieldValue.serverTimestamp(),
        if (!active) 'completedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _toast(active
          ? 'Medication set to Active ✅'
          : 'Medication set to Completed ✅');
    } catch (e) {
      _toast('Update failed: $e');
    }
  }

  Future<void> _editMedDialog({
    required String medId,
    required Map<String, dynamic> med,
  }) async {
    final nameCtrl =
        TextEditingController(text: (med['name'] ?? '').toString());
    final dosageCtrl =
        TextEditingController(text: (med['dosage'] ?? '').toString());
    final instrCtrl =
        TextEditingController(text: (med['instruction'] ?? '').toString());

    final times = ((med['times'] as List?)?.map((e) => e.toString()).toList() ??
        <String>[]);
    final timesCtrl = TextEditingController(text: times.join(', '));

    final totalCtrl = TextEditingController(
      text: (med['totalDoses'] ?? 0).toString(),
    );

    final res = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Edit Medication'),
        content: SingleChildScrollView(
          child: Column(
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Medicine name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dosageCtrl,
                decoration:
                    const InputDecoration(labelText: 'Dosage (e.g. 1 tab)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: instrCtrl,
                decoration: const InputDecoration(labelText: 'Instruction'),
                maxLines: 2,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: timesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Times (HH:mm, comma separated)',
                  hintText: '08:00, 13:00, 20:00',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: totalCtrl,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Total doses (0 = unlimited)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (res != true) {
      nameCtrl.dispose();
      dosageCtrl.dispose();
      instrCtrl.dispose();
      timesCtrl.dispose();
      totalCtrl.dispose();
      return;
    }

    try {
      final name = nameCtrl.text.trim();
      final dosage = dosageCtrl.text.trim();
      final instruction = instrCtrl.text.trim();

      final parsedTimes = timesCtrl.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();

      final total = int.tryParse(totalCtrl.text.trim()) ?? 0;

      await _medsRef.doc(medId).set({
        'name': name,
        'dosage': dosage,
        'instruction': instruction,
        'times': parsedTimes,
        'totalDoses': total,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _toast('Medication updated ✅');
    } catch (e) {
      _toast('Save failed: $e');
    } finally {
      nameCtrl.dispose();
      dosageCtrl.dispose();
      instrCtrl.dispose();
      timesCtrl.dispose();
      totalCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _rxRef.snapshots(),
      builder: (context, rxSnap) {
        if (rxSnap.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (rxSnap.hasError) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Edit Prescription'),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: _close,
              ),
            ),
            body: Center(child: Text('Error: ${rxSnap.error}')),
          );
        }

        final rxDoc = rxSnap.data;
        if (rxDoc == null || !rxDoc.exists) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Edit Prescription'),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: _close,
              ),
            ),
            body: const Center(child: Text('Prescription not found.')),
          );
        }

        final rx = rxDoc.data() ?? {};
        final patientName = (rx['patientName'] ?? '-').toString();
        final patientIC = (rx['patientIC'] ?? '-').toString();
        final staffEmail = (rx['staffEmail'] ?? '-').toString();
        final symptoms = (rx['symptoms'] ?? '').toString();

        // Load symptoms into controller once (avoid cursor jump)
        if (!_symptomsLoadedOnce) {
          _symptomsLoadedOnce = true;
          _symptomsLoadedValue = symptoms;
          _symptomsCtrl.text = symptoms;
        } else {
          if (_symptomsCtrl.text == _symptomsLoadedValue &&
              symptoms != _symptomsLoadedValue) {
            _symptomsLoadedValue = symptoms;
            _symptomsCtrl.text = symptoms;
          }
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Edit Prescription'),
            leading: IconButton(
              tooltip: 'Close',
              onPressed: _close,
              icon: const Icon(Icons.close),
            ),
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.receipt_long_outlined),
                      title: Text(patientName),
                      subtitle: Text(
                        'IC: $patientIC\nStaff: $staffEmail\nRx: ${widget.rxId}',
                      ),
                      isThreeLine: true,
                    ),
                  ),
                  const SizedBox(height: 12),

                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Prescription Notes / Symptoms',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _symptomsCtrl,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              hintText: 'e.g. Fever, cough, headache…',
                            ),
                          ),
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed: _saving ? null : _saveSymptoms,
                            icon: _saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.save),
                            label: Text(_saving ? 'Saving…' : 'Save Notes'),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Medications',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: 8),

                  Expanded(
                    child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: _medsRef.snapshots(),
                      builder: (context, medsSnap) {
                        if (medsSnap.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        if (medsSnap.hasError) {
                          return Center(child: Text('Error: ${medsSnap.error}'));
                        }

                        final docs = medsSnap.data?.docs ?? [];
                        if (docs.isEmpty) {
                          return const Center(
                            child: Text('No medications yet for this prescription.'),
                          );
                        }

                        return ListView.separated(
                          itemCount: docs.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, i) {
                            final d = docs[i];
                            final med = d.data();
                            final medId = d.id;

                            final name = (med['name'] ?? '-').toString();
                            final dosage = (med['dosage'] ?? '').toString();
                            final instruction =
                                (med['instruction'] ?? '').toString();
                            final active = (med['active'] ?? true) as bool;
                            final times = (med['times'] as List?)
                                    ?.map((e) => e.toString())
                                    .toList() ??
                                <String>[];
                            final total = (med['totalDoses'] ?? 0) as int;
                            final taken = (med['takenCount'] ?? 0) as int;
                            final skipped = (med['skippedCount'] ?? 0) as int;

                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.medication_outlined),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            '$name${dosage.isNotEmpty ? " • $dosage" : ""}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Chip(
                                          label: Text(active ? 'Active' : 'Completed'),
                                        ),
                                        PopupMenuButton<String>(
                                          onSelected: (v) async {
                                            if (v == 'edit') {
                                              await _editMedDialog(
                                                medId: medId,
                                                med: med,
                                              );
                                            } else if (v == 'delete') {
                                              await _deleteMed(medId);
                                            } else if (v == 'active') {
                                              await _toggleMedActive(medId, true);
                                            } else if (v == 'completed') {
                                              await _toggleMedActive(medId, false);
                                            }
                                          },
                                          itemBuilder: (_) => [
                                            const PopupMenuItem(
                                              value: 'edit',
                                              child: Text('Edit'),
                                            ),
                                            const PopupMenuDivider(),
                                            PopupMenuItem(
                                              value: active ? 'completed' : 'active',
                                              child: Text(active
                                                  ? 'Mark Completed'
                                                  : 'Mark Active'),
                                            ),
                                            const PopupMenuDivider(),
                                            const PopupMenuItem(
                                              value: 'delete',
                                              child: Text('Delete'),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(instruction.isNotEmpty ? instruction : '-'),
                                    const SizedBox(height: 6),
                                    Text('Times: ${times.isEmpty ? "-" : times.join(", ")}'),
                                    const SizedBox(height: 6),
                                    Text('Taken: $taken  •  Skipped: $skipped  •  Total: $total'),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}