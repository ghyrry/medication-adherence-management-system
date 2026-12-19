import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'features/auth/login_page.dart';
import 'features/patient/patient_home_page.dart';
import 'features/patient/patient_history_page.dart';

import 'features/staff/staff_home_page.dart';
import 'features/staff/create_prescription_page.dart';
import 'features/staff/patient_management_page.dart';
import 'features/staff/staff_patient_detail_page.dart';
import 'features/staff/edit_prescription_page.dart';
import 'features/staff/patient_search_page.dart';
import 'features/staff/staff_profile_page.dart';
import 'features/patient/patient_profile_page.dart';

/// GoRouter needs a Listenable to refresh redirects when auth changes.
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    _sub = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

/// Simple splash while we figure out role routing.
class _SplashPage extends StatelessWidget {
  const _SplashPage();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(),
          ),
        ),
      ),
    );
  }
}

final appRouter = GoRouter(
  initialLocation: '/',
  refreshListenable: GoRouterRefreshStream(
    FirebaseAuth.instance.authStateChanges(),
  ),
  routes: [
    GoRoute(
      path: '/',
      builder: (_, __) => const _SplashPage(),
    ),
    GoRoute(
      path: '/login',
      builder: (_, __) => const LoginPage(),
    ),

    // Patient
    GoRoute(
      path: '/patient',
      builder: (_, __) => const PatientHomePage(),
    ),
    GoRoute(
      path: '/patient/history',
      builder: (_, __) => const PatientHistoryPage(),
    ),
    GoRoute(
      path: '/patient/profile',
      builder: (_, __) => const PatientProfilePage(),
    ),

    // Staff
    GoRoute(
      path: '/staff',
      builder: (_, __) => const StaffHomePage(),
    ),

    GoRoute(
      path: '/staff/find',
      builder: (_, __) => const FindPatientPage(),
    ),

    GoRoute(
      path: '/staff/create',
      builder: (_, __) => const CreatePrescriptionPage(),
    ),

    // Staff patient management
    GoRoute(
      path: '/staff/patients',
      builder: (_, __) => const PatientManagementPage(),
    ),
    GoRoute(
      path: '/staff/patient/:uid',
      builder: (_, state) => StaffPatientDetailPage(
        patientUid: state.pathParameters['uid']!,
      ),
    ),
    GoRoute(
      path: '/staff/rx/:rxId/edit',
      builder: (_, state) => EditPrescriptionPage(
        rxId: state.pathParameters['rxId']!,
      ),
    ),
        // ✅ NEW: Staff profile
    GoRoute(
      path: '/staff/profile',
      builder: (_, __) => const StaffProfilePage(),
    ),
  ],

  redirect: (context, state) async {
    final user = FirebaseAuth.instance.currentUser;
    final loc = state.uri.toString();
    final goingToLogin = loc == '/login';

    // Not logged in
    if (user == null) {
      return goingToLogin ? null : '/login';
    }

    // Logged in: read role + disabled from Firestore
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      final data = doc.data();

      if (data == null) {
        // user exists in Auth but missing profile
        return '/login';
      }

      final role = (data['role'] ?? '').toString();
      final disabled = (data['disabled'] ?? false) as bool;

      // Block disabled accounts
      if (disabled) {
        return '/login';
      }

      if (role != 'patient' && role != 'staff') {
        // profile not ready yet
        return loc == '/' ? null : '/';
      }

      final isPatient = role == 'patient';
      final isStaff = role == 'staff';

      // If on splash/login -> route to correct home
      if (loc == '/' || loc == '/login') {
        return isPatient ? '/patient' : '/staff';
      }

      // Patient can't access staff routes
      if (isPatient && loc.startsWith('/staff')) {
        return '/patient';
      }

      // Staff can't access patient routes
      if (isStaff && loc.startsWith('/patient')) {
        return '/staff';
      }

      return null;
    } catch (_) {
      // Firestore temporarily fails -> keep splash
      return loc == '/' ? null : '/';
    }
  },
);