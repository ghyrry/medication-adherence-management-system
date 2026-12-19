import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../shared/firestore_service.dart';
import '../shared/notification_service.dart';
class PatientHomePage extends StatefulWidget {
  const PatientHomePage({super.key});

  @override
  State<PatientHomePage> createState() => _PatientHomePageState();
}

class _PatientHomePageState extends State<PatientHomePage> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = const [
      _PatientHomeTab(),
      _PatientScheduleTab(),
      _PatientProfileTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          index == 0
              ? 'Patient Home'
              : index == 1
                  ? 'Schedule'
                  : 'Profile',
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: pages[index],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.schedule_outlined),
            selectedIcon: Icon(Icons.schedule),
            label: 'Schedule',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

/// =========================
/// HOME TAB
/// - Shows latest prescription
/// - Syncs notifications + caches schedule (for app-killed reminders)
/// - Allows Taken + Skipped with logs
/// =========================
class _PatientHomeTab extends StatefulWidget {
  const _PatientHomeTab();

  @override
  State<_PatientHomeTab> createState() => _PatientHomeTabState();
}

class _PatientHomeTabState extends State<_PatientHomeTab> {
  final _svc = FirestoreService.instance;

  String _lastSig = '';
  bool _syncRunning = false;
  Timer? _debounce;

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _signatureFor(String rxId, List<Map<String, dynamic>> meds) {
    final items = meds.map((m) {
      final id = (m['id'] ?? '').toString();
      final active = (m['active'] ?? true).toString();
      final taken = (m['takenCount'] ?? 0).toString();
      final skipped = (m['skippedCount'] ?? 0).toString();
      final total = (m['totalDoses'] ?? 0).toString();
      final times =
          ((m['times'] as List?)?.map((e) => e.toString()).toList() ?? <String>[])
              .join(',');
      return '$id|$active|$taken|$skipped|$total|$times';
    }).toList()
      ..sort();

    return '$rxId::${items.join('##')}';
  }

  List<Map<String, dynamic>> _toCacheItems({
    required String rxId,
    required List<Map<String, dynamic>> meds,
  }) {
    final items = <Map<String, dynamic>>[];
    for (final m in meds) {
      final medId = (m['id'] ?? '').toString();
      if (medId.isEmpty) continue;

      final name = (m['name'] ?? '').toString();
      final dosage = (m['dosage'] ?? '').toString();
      final active = (m['active'] ?? true) as bool;
      final times = (m['times'] as List?)?.map((e) => e.toString()).toList() ?? <String>[];

      items.add({
        'rxId': rxId,
        'medId': medId,
        'name': name,
        'dosage': dosage,
        'times': times,
        'active': active,
      });
    }
    return items;
  }

  Future<void> _syncAndCache({
    required String rxId,
    required List<Map<String, dynamic>> meds,
  }) async {
    if (_syncRunning) return;
    _syncRunning = true;

    try {
      await NotificationService.instance.init();
      final items = _toCacheItems(rxId: rxId, meds: meds);
      await NotificationService.instance.saveScheduleToCacheAndSchedule(items);
    } catch (_) {
      // ignore
    } finally {
      _syncRunning = false;
    }
  }

  void _requestSyncAndCache({
    required String rxId,
    required List<Map<String, dynamic>> meds,
  }) {
    final sig = _signatureFor(rxId, meds);
    if (sig == _lastSig) return;
    _lastSig = sig;

    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      unawaited(_syncAndCache(rxId: rxId, meds: meds));
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _svc.latestPrescriptionForCurrentPatient(),
      builder: (context, rxSnap) {
        if (rxSnap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (rxSnap.hasError) {
          return Center(child: Text('Error loading prescription: ${rxSnap.error}'));
        }

        final docs = rxSnap.data?.docs ?? [];
        if (docs.isEmpty) {
          return const Center(
            child: Text(
              'No prescription found yet.\n\nAsk medical staff to create a prescription using your IC number.',
              textAlign: TextAlign.center,
            ),
          );
        }

        final rxDoc = docs.first;
        final rxId = rxDoc.id;
        final rx = rxDoc.data();

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _svc.medsForPrescription(rxId),
          builder: (context, medsSnap) {
            if (medsSnap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (medsSnap.hasError) {
              return Center(child: Text('Error loading meds: ${medsSnap.error}'));
            }

            final medsDocs = medsSnap.data?.docs ?? [];
            final meds = medsDocs.map((d) => {'id': d.id, ...d.data()}).toList();

            // ✅ keep notifications alive even if app is killed (cache+reschedule)
            _requestSyncAndCache(rxId: rxId, meds: meds);

            return ListView(
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const CircleAvatar(child: Icon(Icons.person)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (rx['patientName'] ?? '-').toString(),
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text('IC: ${(rx['patientIC'] ?? '-').toString()}'),
                              Text('Prescription: $rxId'),
                              Text('Staff: ${(rx['staffEmail'] ?? '-').toString()}'),
                              if ((rx['symptoms'] ?? '').toString().trim().isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text('Notes: ${(rx['symptoms']).toString()}'),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Your Medications', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),

                if (meds.isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text('No medications found under this prescription.'),
                      subtitle: Text('Ask staff to add at least 1 medication.'),
                    ),
                  ),

                ...meds.map((m) {
                  final medId = (m['id'] ?? '').toString();

                  final name = (m['name'] ?? '').toString();
                  final dosage = (m['dosage'] ?? '').toString();
                  final instruction = (m['instruction'] ?? '').toString();

                  final times = (m['times'] as List?)?.map((e) => e.toString()).toList() ?? <String>[];

                  final total = (m['totalDoses'] ?? 0) as int;
                  final taken = (m['takenCount'] ?? 0) as int;
                  final skipped = (m['skippedCount'] ?? 0) as int;
                  final active = (m['active'] ?? true) as bool;

                  final canAct = active && (total <= 0 || taken < total);
                  final progress = total <= 0 ? 0.0 : (taken / total).clamp(0.0, 1.0);

                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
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
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              Chip(
                                label: Text(
                                  active ? 'Active' : 'Completed',
                                  style: TextStyle(
                                    color: active ? Colors.green.shade800 : null,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                backgroundColor:
                                    active ? Colors.green.shade100 : null,
                                side: active
                                    ? BorderSide(color: Colors.green.shade400)
                                    : null,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          Text(instruction.isNotEmpty ? instruction : '-'),
                          const SizedBox(height: 6),
                          Text('Times: ${times.isEmpty ? "-" : times.join(", ")}'),

                          const SizedBox(height: 10),
                          LinearProgressIndicator(value: progress),
                          const SizedBox(height: 6),
                          Text('Taken: $taken / $total   •   Skipped: $skipped'),

                          const SizedBox(height: 12),

                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  onPressed: !canAct
                                      ? null
                                      : () async {
                                          try {
                                            final res = await _svc.markDoseAction(
                                              rxId: rxId,
                                              medId: medId,
                                              action: DoseActionType.taken,
                                            );

                                            if (res.becameCompleted) {
                                              await NotificationService.instance.cancelAllForMed(
                                                rxId: rxId,
                                                medId: medId,
                                                times: times,
                                              );
                                            }
                                            _toast(res.message);
                                            // Snapshot refresh will update UI + notification cache.
                                          } catch (e) {
                                            _toast('Failed: $e');
                                          }
                                        },
                                  icon: const Icon(Icons.check),
                                  label: const Text('Taken'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: !canAct
                                      ? null
                                      : () async {
                                          try {
                                            final res = await _svc.markDoseAction(
                                              rxId: rxId,
                                              medId: medId,
                                              action: DoseActionType.skipped,
                                            );
                                            _toast(res.message);
                                            // Snapshot refresh will update UI + notification cache.
                                          } catch (e) {
                                            _toast('Failed: $e');
                                          }
                                        },
                                  icon: const Icon(Icons.remove_circle_outline),
                                  label: const Text('Skipped'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            );
          },
        );
      },
    );
  }
}

/// =========================
/// SCHEDULE TAB
/// =========================
class _PatientScheduleTab extends StatelessWidget {
  const _PatientScheduleTab();

  @override
  Widget build(BuildContext context) {
    final svc = FirestoreService.instance;

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: svc.latestPrescriptionForCurrentPatient(),
      builder: (context, rxSnap) {
        if (rxSnap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (rxSnap.hasError) {
          return Center(child: Text('Error: ${rxSnap.error}'));
        }

        final docs = rxSnap.data?.docs ?? [];
        if (docs.isEmpty) {
          return const Center(
            child: Text(
              'No schedule available yet.\nAsk staff to create your prescription using your IC number.',
              textAlign: TextAlign.center,
            ),
          );
        }

        final rxId = docs.first.id;

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: svc.medsForPrescription(rxId),
          builder: (context, medsSnap) {
            if (medsSnap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (medsSnap.hasError) {
              return Center(child: Text('Error loading meds: ${medsSnap.error}'));
            }

            final meds = medsSnap.data?.docs.map((d) => d.data()).toList() ?? [];

            final Map<String, List<String>> byTime = {};
            for (final med in meds) {
              final active = (med['active'] ?? true) as bool;
              if (!active) continue;

              final name = (med['name'] ?? '').toString();
              final dosage = (med['dosage'] ?? '').toString();
              final times =
                  (med['times'] as List?)?.map((e) => e.toString()).toList() ?? [];

              for (final t in times) {
                byTime.putIfAbsent(t, () => []).add(
                      '$name${dosage.isNotEmpty ? " ($dosage)" : ""}',
                    );
              }
            }

            final timesSorted = byTime.keys.toList()..sort();

            return ListView(
              children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.today_outlined),
                    title: const Text('Today Schedule'),
                    subtitle: Text('Based on latest prescription: $rxId'),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Medication Timeline', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (timesSorted.isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text('No active medication times found.'),
                      subtitle: Text('If you completed all doses, everything will disappear here.'),
                    ),
                  ),
                ...timesSorted.map((t) {
                  final items = byTime[t]!;
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.schedule),
                      title: Text(t),
                      subtitle: Text(items.join('\n')),
                      isThreeLine: items.length > 1,
                    ),
                  );
                }),
              ],
            );
          },
        );
      },
    );
  }
}

/// =========================
/// PROFILE TAB
/// =========================

class _PatientProfileTab extends StatelessWidget {
  const _PatientProfileTab();

  void _toast(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid;

    if (uid == null) {
      return const Center(child: Text('Not logged in.'));
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').doc(uid).snapshots(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snap.hasError) {
          return Center(child: Text('Error: ${snap.error}'));
        }

        final data = snap.data?.data() ?? {};
        final name = (data['name'] ?? '-').toString();
        final ic = (data['ic'] ?? '-').toString();
        final email = user?.email ?? '-';

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            /// =====================
            /// PROFILE CARD
            /// =====================
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 26,
                      child: Icon(Icons.person, size: 28),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(email),
                          const SizedBox(height: 4),
                          Text('IC: $ic'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            /// =====================
            /// EDIT PROFILE
            /// =====================
            Card(
              child: ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('Edit My Profile'),
                subtitle: const Text('Name, contact info, medical info'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  context.push('/patient/profile');
                },
              ),
            ),

            const SizedBox(height: 8),

            /// =====================
            /// MEDICATION HISTORY
            /// =====================
            Card(
              child: ListTile(
                leading: const Icon(Icons.history),
                title: const Text('Medication History'),
                subtitle: const Text('View taken / skipped records'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  context.push('/patient/history');
                },
              ),
            ),

            const SizedBox(height: 24),

            /// =====================
            /// LOGOUT
            /// =====================
            OutlinedButton.icon(
              icon: const Icon(Icons.logout),
              label: const Text('Logout'),
              onPressed: () async {
                await FirebaseAuth.instance.signOut();
                if (context.mounted) {
                  context.go('/');
                }
              },
            ),
          ],
        );
      },
    );
  }
}
