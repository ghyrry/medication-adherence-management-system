import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Result returned after marking a dose action.
class DoseActionResult {
  final bool becameCompleted;
  final String message;

  const DoseActionResult({
    required this.becameCompleted,
    required this.message,
  });
}

enum DoseActionType { taken, skipped }

class FirestoreService {
  FirestoreService._();
  static final instance = FirestoreService._();

  final _db = FirebaseFirestore.instance;

  String? get maybeUid => FirebaseAuth.instance.currentUser?.uid;
  String get uid => FirebaseAuth.instance.currentUser!.uid;
  String get email => FirebaseAuth.instance.currentUser!.email ?? '';

  // ----------------------------
  // USER PROFILE / AUTH HELPERS
  // ----------------------------

  Future<void> createOrUpdateUser({
    required String role,
    required String name,
    String? icDigits, // only for patient
  }) async {
    final ref = _db.collection('users').doc(uid);

    await ref.set({
      'role': role,
      'name': name.trim(),
      'email': email,
      if (icDigits != null) 'ic': icDigits,
      'disabled': false,
      'updatedAt': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    if (role == 'patient' && icDigits != null) {
      await _db.collection('patientIndex').doc(icDigits).set({
        'uid': uid,
        'name': name.trim(),
        'ic': icDigits,
        'disabled': false,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
  }

  Future<void> saveFcmToken(String token) async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;

    await _db.collection('users').doc(u.uid).set({
      'fcmToken': token,
      'fcmUpdatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<Map<String, dynamic>?> findPatientByIc(String icDigits) async {
    final doc = await _db.collection('patientIndex').doc(icDigits).get();
    if (!doc.exists) return null;
    final data = doc.data()!;
    return {
      'uid': data['uid'],
      'name': data['name'],
      'ic': icDigits,
      'disabled': data['disabled'] ?? false,
    };
  }

  // ----------------------------
  // STAFF: PATIENT MANAGEMENT
  // ----------------------------

  Stream<QuerySnapshot<Map<String, dynamic>>> streamPatients({
    int limit = 50,
  }) {
    return _db
        .collection('users')
        .where('role', isEqualTo: 'patient')
        .orderBy('updatedAt', descending: true)
        .limit(limit)
        .snapshots();
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> searchPatientsByNameOrEmail(
    String q, {
    int limit = 50,
  }) async {
    // Simple "contains" search is not supported by Firestore.
    // We'll do a basic prefix search on nameLower if you store it.
    // For now: fallback to pulling patients & filtering client-side (ok for prototype).
    final snap = await _db
        .collection('users')
        .where('role', isEqualTo: 'patient')
        .limit(limit)
        .get();

    final qq = q.trim().toLowerCase();
    return snap.docs.where((d) {
      final data = d.data();
      final name = (data['name'] ?? '').toString().toLowerCase();
      final email = (data['email'] ?? '').toString().toLowerCase();
      final ic = (data['ic'] ?? '').toString().toLowerCase();
      return name.contains(qq) || email.contains(qq) || ic.contains(qq);
    }).toList();
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> streamUser(String userUid) {
    return _db.collection('users').doc(userUid).snapshots();
  }

  Future<void> updatePatientProfile({
    required String patientUid,
    required String name,
    required String emailValue, // display only; auth email can't be changed here
    required String icDigits,
  }) async {
    // Update user doc
    await _db.collection('users').doc(patientUid).set({
      'name': name.trim(),
      'ic': icDigits,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    // Keep patientIndex in sync:
    await _db.collection('patientIndex').doc(icDigits).set({
      'uid': patientUid,
      'name': name.trim(),
      'ic': icDigits,
      'disabled': false,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// ✅ Safe "Delete": deactivate patient (recommended)
  /// - Sets users/{uid}.disabled=true
  /// - Sets patientIndex/{ic}.disabled=true (if exists)
  /// - Optionally sets all active meds to inactive (stop reminders)
  Future<void> deactivatePatient({
    required String patientUid,
  }) async {
    final userSnap = await _db.collection('users').doc(patientUid).get();
    if (!userSnap.exists) return;

    final data = userSnap.data() ?? {};
    final ic = (data['ic'] ?? '').toString();

    final batch = _db.batch();

    batch.set(_db.collection('users').doc(patientUid), {
      'disabled': true,
      'updatedAt': FieldValue.serverTimestamp(),
      'disabledAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    if (ic.isNotEmpty) {
      batch.set(_db.collection('patientIndex').doc(ic), {
        'disabled': true,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }

    await batch.commit();
  }

  // ----------------------------
  // STAFF: PRESCRIPTIONS MANAGEMENT
  // ----------------------------

  Stream<QuerySnapshot<Map<String, dynamic>>> prescriptionsForPatient(String patientUid) {
    return _db
        .collection('prescriptions')
        .where('patientUid', isEqualTo: patientUid)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  Future<void> updatePrescription({
    required String rxId,
    required String symptoms,
    required String status, // active/closed
  }) async {
    await _db.collection('prescriptions').doc(rxId).set({
      'symptoms': symptoms.trim(),
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> deletePrescription(String rxId) async {
    // Delete meds subcollection docs first
    final medsSnap = await _db.collection('prescriptions').doc(rxId).collection('meds').get();
    final batch = _db.batch();
    for (final d in medsSnap.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_db.collection('prescriptions').doc(rxId));
    await batch.commit();
  }

  Future<void> updateMed({
    required String rxId,
    required String medId,
    required Map<String, dynamic> patch,
  }) async {
    await _db
        .collection('prescriptions')
        .doc(rxId)
        .collection('meds')
        .doc(medId)
        .set({
      ...patch,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> deleteMed({
    required String rxId,
    required String medId,
  }) async {
    await _db.collection('prescriptions').doc(rxId).collection('meds').doc(medId).delete();
  }

  // ----------------------------
  // EXISTING: CREATE RX + PATIENT VIEW
  // ----------------------------

  Future<String> createPrescription({
    required String patientUid,
    required String patientIC,
    required String patientName,
    required String symptoms,
    required List<Map<String, dynamic>> meds,
  }) async {
    final rxRef = await _db.collection('prescriptions').add({
      'patientUid': patientUid,
      'patientIC': patientIC,
      'patientName': patientName,
      'staffUid': uid,
      'staffEmail': email,
      'symptoms': symptoms.trim(),
      'status': 'active',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final batch = _db.batch();
    for (final med in meds) {
      final medRef = rxRef.collection('meds').doc();
      batch.set(medRef, {
        ...med,
        'takenCount': 0,
        'skippedCount': 0,
        'active': true,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();

    return rxRef.id;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> latestPrescriptionForCurrentPatient() {
    return _db
        .collection('prescriptions')
        .where('patientUid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(1)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> medsForPrescription(String rxId) {
    return _db.collection('prescriptions').doc(rxId).collection('meds').snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> myMedLogs({int limit = 200}) {
    return _db
        .collection('medLogs')
        .where('patientUid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots();
  }

  Future<DoseActionResult> markDoseAction({
    required String rxId,
    required String medId,
    required DoseActionType action,
    String? hhmm,
    String? note,
  }) async {
    final medRef = _db.collection('prescriptions').doc(rxId).collection('meds').doc(medId);
    final logRef = _db.collection('medLogs').doc();

    return _db.runTransaction((tx) async {
      final medSnap = await tx.get(medRef);
      if (!medSnap.exists) {
        return const DoseActionResult(becameCompleted: false, message: 'Medication not found.');
      }

      final data = medSnap.data() as Map<String, dynamic>;
      final bool active = (data['active'] ?? true) as bool;

      final String medName = (data['name'] ?? '').toString();
      final String dosage = (data['dosage'] ?? '').toString();

      if (!active) {
        return const DoseActionResult(becameCompleted: false, message: 'This medication is already completed.');
      }

      final int taken = (data['takenCount'] ?? 0) as int;
      final int skipped = (data['skippedCount'] ?? 0) as int;
      final int total = (data['totalDoses'] ?? 0) as int;

      int newTaken = taken;
      int newSkipped = skipped;
      bool becameCompleted = false;

      if (action == DoseActionType.taken) {
        newTaken = taken + 1;
        if (total > 0 && newTaken >= total) becameCompleted = true;
      } else {
        newSkipped = skipped + 1;
      }

      final update = <String, dynamic>{
        'takenCount': newTaken,
        'skippedCount': newSkipped,
        'updatedAt': FieldValue.serverTimestamp(),
        'lastActionAt': FieldValue.serverTimestamp(),
        'lastAction': action == DoseActionType.taken ? 'taken' : 'skipped',
        if (hhmm != null) 'lastActionTime': hhmm,
      };

      if (becameCompleted) {
        update['active'] = false;
        update['completedAt'] = FieldValue.serverTimestamp();
      }

      tx.update(medRef, update);

      tx.set(logRef, {
        'patientUid': uid,
        'rxId': rxId,
        'medId': medId,
        'action': action == DoseActionType.taken ? 'taken' : 'skipped',
        'medName': medName,
        'dosage': dosage,
        if (hhmm != null) 'hhmm': hhmm,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      final msg = action == DoseActionType.taken
          ? (becameCompleted ? 'Marked taken. Medication completed ✅' : 'Marked taken ✅')
          : 'Marked skipped ⚠️';

      return DoseActionResult(becameCompleted: becameCompleted, message: msg);
    });
  }
}