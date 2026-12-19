import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../auth/role_guard.dart';

class PatientHome extends StatefulWidget {
  const PatientHome({super.key});

  @override
  State<PatientHome> createState() => _PatientHomeState();
}

class _PatientHomeState extends State<PatientHome> {
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _guard();
  }

  Future<void> _guard() async {
    final role = await checkUserRole();
    if (role != 'patient') {
      await FirebaseAuth.instance.signOut();
      if (mounted) Navigator.of(context).pushReplacementNamed('/login');
    }
    setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Patient Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
              if (mounted) Navigator.of(context).pushReplacementNamed('/login');
            },
          )
        ],
      ),
      body: const Center(
        child: Text(
          'Welcome Patient 👋\nMedication reminders will appear here.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
