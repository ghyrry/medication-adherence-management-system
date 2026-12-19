import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../common/app_scaffold.dart';
import '../shared/firestore_service.dart';

class CreatePrescriptionPage extends StatefulWidget {
  const CreatePrescriptionPage({super.key});

  @override
  State<CreatePrescriptionPage> createState() => _CreatePrescriptionPageState();
}

class _CreatePrescriptionPageState extends State<CreatePrescriptionPage> {
  final symptoms = TextEditingController();

  final medName = TextEditingController();
  final dosage = TextEditingController();
  final instruction = TextEditingController();
  final times = TextEditingController(text: '08:00, 14:00, 20:00');
  final totalDoses = TextEditingController(text: '8');

  final List<Map<String, dynamic>> meds = [];

  bool saving = false;

  List<String> _parseTimes(String raw) {
    return raw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  }

  void _addMed() {
    final name = medName.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter medicine name')));
      return;
    }

    final t = _parseTimes(times.text);
    final td = int.tryParse(totalDoses.text.trim()) ?? 0;
    if (t.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter at least 1 time')));
      return;
    }
    if (td <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Total doses must be > 0')));
      return;
    }

    meds.add({
      'name': name,
      'dosage': dosage.text.trim(),
      'instruction': instruction.text.trim(),
      'times': t,
      'totalDoses': td,
    });

    medName.clear();
    dosage.clear();
    instruction.clear();
    // keep times and totalDoses for faster input

    setState(() {});
  }

  void _removeMed(int index) {
    meds.removeAt(index);
    setState(() {});
  }

  Future<void> _savePrescription(Map<String, dynamic> patient) async {
    if (meds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add at least 1 medication')));
      return;
    }

    setState(() => saving = true);
    try {
      final rxId = await FirestoreService.instance.createPrescription(
        patientUid: patient['uid'],
        patientIC: patient['ic'],
        patientName: patient['name'],
        symptoms: symptoms.text.trim(),
        meds: meds,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved: $rxId')));
      context.go('/staff');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final patient = GoRouterState.of(context).extra as Map<String, dynamic>?;

    if (patient == null) {
      return AppScaffold(
        title: 'Create Prescription',
        subtitle: 'No patient selected.',
        body: Center(
          child: FilledButton.icon(
            onPressed: () => context.go('/staff/find'),
            icon: const Icon(Icons.search),
            label: const Text('Find Patient by IC'),
          ),
        ),
      );
    }

    return AppScaffold(
      title: 'Create Prescription',
      subtitle: 'Patient is locked. Add multiple medicines below.',
      body: ListView(
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(patient['name']),
              subtitle: Text('IC: ${patient['ic']}'),
            ),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: symptoms,
            decoration: const InputDecoration(
              labelText: 'Symptoms / Notes',
              prefixIcon: Icon(Icons.notes_outlined),
            ),
          ),
          const SizedBox(height: 16),

          Text('Add Medication', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),

          TextField(
            controller: medName,
            decoration: const InputDecoration(
              labelText: 'Medicine Name',
              prefixIcon: Icon(Icons.medication_outlined),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: dosage,
            decoration: const InputDecoration(
              labelText: 'Dosage (e.g., 500mg)',
              prefixIcon: Icon(Icons.scale_outlined),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: instruction,
            decoration: const InputDecoration(
              labelText: 'Instruction (e.g., After food)',
              prefixIcon: Icon(Icons.info_outline),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: times,
            decoration: const InputDecoration(
              labelText: 'Times (comma separated)',
              prefixIcon: Icon(Icons.schedule_outlined),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: totalDoses,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Total doses (e.g., 8)',
              prefixIcon: Icon(Icons.repeat),
            ),
          ),
          const SizedBox(height: 12),

          FilledButton.icon(
            onPressed: saving ? null : _addMed,
            icon: const Icon(Icons.add),
            label: const Text('Add Medicine'),
          ),

          const SizedBox(height: 16),
          Text('Medicine List', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),

          if (meds.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('No medicines added yet.'),
              ),
            ),

          ...List.generate(meds.length, (i) {
            final m = meds[i];
            final t = (m['times'] as List).join(', ');
            return Card(
              child: ListTile(
                leading: const Icon(Icons.medication_outlined),
                title: Text('${m['name']} • ${m['dosage'] ?? ''}'),
                subtitle: Text(
                  '${m['instruction'] ?? ''}\nTimes: $t\nTotal doses: ${m['totalDoses']}',
                ),
                isThreeLine: true,
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: saving ? null : () => _removeMed(i),
                ),
              ),
            );
          }),

          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: saving ? null : () => _savePrescription(patient),
            icon: saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save),
            label: Text(saving ? 'Saving…' : 'Save Prescription'),
          ),
        ],
      ),
    );
  }
}
