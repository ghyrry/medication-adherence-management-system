import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../common/app_scaffold.dart';
import '../shared/firestore_service.dart';
import '../shared/ic_utils.dart';

class FindPatientPage extends StatefulWidget {
  const FindPatientPage({super.key});

  @override
  State<FindPatientPage> createState() => _FindPatientPageState();
}

class _FindPatientPageState extends State<FindPatientPage> {
  final icCtrl = TextEditingController();
  bool loading = false;
  Map<String, dynamic>? patient;

  @override
  void dispose() {
    icCtrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final ic = normalizeIc(icCtrl.text);

    if (!isValidIc(ic)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid IC (12 digits).')),
      );
      return;
    }

    setState(() {
      loading = true;
      patient = null;
    });

    try {
      final found = await FirestoreService.instance.findPatientByIc(ic);

      if (!mounted) return;
      setState(() {
        loading = false;
        patient = found;
      });

      if (found == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Patient not found.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Search failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Find Patient',
      subtitle: 'Search patient by IC number.',
      actions: [
        IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.close),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              context.pop();
            } else {
              context.go('/staff');
            }
          },
        ),
      ],
      body: ListView(
        children: [
          TextField(
            controller: icCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Patient IC (12 digits)',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
            onSubmitted: (_) => _search(),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: loading ? null : _search,
            icon: loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.search),
            label: const Text('Search'),
          ),
          const SizedBox(height: 16),

          if (patient != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text((patient!['name'] ?? '-').toString()),
                subtitle: Text(
                  'IC: ${patient!['ic']}\nUID: ${patient!['uid']}',
                ),
                isThreeLine: true,
                trailing: FilledButton(
                  onPressed: () {
                    // ✅ Use push so staff can come back
                    context.push('/staff/create', extra: patient);
                  },
                  child: const Text('Proceed'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}