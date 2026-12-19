import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../shared/firestore_service.dart';

class PatientManagementPage extends StatefulWidget {
  const PatientManagementPage({super.key});

  @override
  State<PatientManagementPage> createState() => _PatientManagementPageState();
}

class _PatientManagementPageState extends State<PatientManagementPage> {
  final _svc = FirestoreService.instance;
  final _search = TextEditingController();

  bool _searching = false;
  List<dynamic> _results = [];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _doSearch() async {
    final q = _search.text.trim();
    if (q.isEmpty) return;

    setState(() {
      _searching = true;
      _results = [];
    });

    try {
      final docs = await _svc.searchPatientsByNameOrEmail(q);
      if (!mounted) return;
      setState(() {
        _results = docs;
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _searching = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Search failed: $e')),
      );
    }
  }

  void _openPatient(String uid) {
    // ✅ push so back works
    context.push('/staff/patient/$uid');
  }

  @override
  Widget build(BuildContext context) {
    final hasQuery = _search.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Patient Management'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              context.pop();
            } else {
              context.go('/staff');
            }
          },
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      labelText: 'Search (name / email / IC)',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: hasQuery
                          ? IconButton(
                              tooltip: 'Clear',
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _search.clear();
                                setState(() {
                                  _results = [];
                                  _searching = false;
                                });
                              },
                            )
                          : null,
                    ),
                    onSubmitted: (_) => _doSearch(),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: _searching ? null : _doSearch,
                  child: const Text('Search'),
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (_searching) const LinearProgressIndicator(),

            Expanded(
              child: hasQuery
                  ? _buildSearchResults()
                  : _buildRecentPatientsStream(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResults() {
    if (!_searching && _results.isEmpty) {
      return const Center(
        child: Text('No results.\nTry a different name/email/IC.'),
      );
    }

    return ListView(
      children: _results.map((d) {
        final data = d.data() as Map<String, dynamic>;
        final uid = d.id;
        final name = (data['name'] ?? '-').toString();
        final email = (data['email'] ?? '-').toString();
        final ic = (data['ic'] ?? '-').toString();
        final disabled = (data['disabled'] ?? false) as bool;

        return Card(
          child: ListTile(
            leading: Icon(disabled ? Icons.block : Icons.person),
            title: Text(name),
            subtitle: Text('$email\nIC: $ic'),
            isThreeLine: true,
            trailing: disabled
                ? const Chip(label: Text('Disabled'))
                : const Chip(label: Text('Active')),
            onTap: () => _openPatient(uid),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildRecentPatientsStream() {
    return StreamBuilder(
      stream: _svc.streamPatients(limit: 50),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(child: Text('Error: ${snap.error}'));
        }

        final docs = snap.data?.docs ?? [];
        if (docs.isEmpty) {
          return const Center(child: Text('No patients found.'));
        }

        return ListView(
          children: docs.map((d) {
            final data = d.data();
            final uid = d.id;
            final name = (data['name'] ?? '-').toString();
            final email = (data['email'] ?? '-').toString();
            final ic = (data['ic'] ?? '-').toString();
            final disabled = (data['disabled'] ?? false) as bool;

            return Card(
              child: ListTile(
                leading: Icon(disabled ? Icons.block : Icons.person),
                title: Text(name),
                subtitle: Text('$email\nIC: $ic'),
                isThreeLine: true,
                trailing: disabled
                    ? const Chip(label: Text('Disabled'))
                    : const Chip(label: Text('Active')),
                onTap: () => _openPatient(uid),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}