import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../common/app_scaffold.dart';

class StaffHomePage extends StatelessWidget {
  const StaffHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    final user = FirebaseAuth.instance.currentUser;

    return AppScaffold(
      title: 'Medical Staff',
      subtitle: 'Create prescriptions and manage patients.',
      actions: [
        IconButton(
          tooltip: 'My Profile',
          onPressed: () => context.push('/staff/profile'),
          icon: const Icon(Icons.manage_accounts_outlined),
        ),
        IconButton(
          tooltip: 'Logout',
          onPressed: () async {
            await FirebaseAuth.instance.signOut();
            if (context.mounted) context.go('/login');
          },
          icon: const Icon(Icons.logout),
        ),
      ],
      fab: FloatingActionButton.extended(
        // ✅ Use push so back works
        onPressed: () => context.push('/staff/find'),
        icon: const Icon(Icons.add),
        label: const Text('New Prescription'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Staff info card with edit button
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(user?.email ?? 'Unknown'),
              subtitle: const Text('Role: Medical Staff'),
              trailing: IconButton(
                tooltip: 'Edit profile',
                onPressed: () => context.push('/staff/profile'),
                icon: const Icon(Icons.edit),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Patient management shortcut
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: () => context.push('/staff/patients'),
              icon: const Icon(Icons.people_alt_outlined),
              label: const Text('Patient Management'),
            ),
          ),

          const SizedBox(height: 12),

          Text('Recent Prescriptions', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),

          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: db
                  .collection('prescriptions')
                  .orderBy('createdAt', descending: true)
                  .limit(30)
                  .snapshots(),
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
                      'No prescriptions yet.\nTap "New Prescription" to create one.',
                      textAlign: TextAlign.center,
                    ),
                  );
                }

                return ListView.separated(
                  itemCount: docs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, i) {
                    final doc = docs[i];
                    final data = doc.data();

                    final patientName = (data['patientName'] ?? '-').toString();
                    final staffEmail = (data['staffEmail'] ?? '-').toString();
                    final symptoms = (data['symptoms'] ?? '').toString();

                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: Text(patientName),
                        subtitle: Text(
                          'Rx: ${doc.id}\nStaff: $staffEmail${symptoms.trim().isNotEmpty ? "\nNotes: $symptoms" : ""}',
                        ),
                        isThreeLine: true,
                        trailing: const Icon(Icons.edit),
                        onTap: () {
                          // ✅ push so back works
                          context.push('/staff/rx/${doc.id}/edit');
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
