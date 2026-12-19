import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../shared/firestore_service.dart';
import '../shared/ic_utils.dart';

enum RoleType { patient, staff }

enum AuthMode { login, register }

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  RoleType role = RoleType.patient;
  AuthMode mode = AuthMode.login;

  final emailCtrl = TextEditingController();
  final passCtrl = TextEditingController();

  // Register extras
  final nameCtrl = TextEditingController();
  final icCtrl = TextEditingController();

  bool loading = false;
  bool hidePass = true;

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String get _roleLabel =>
      role == RoleType.patient ? 'Patient' : 'Medical Staff';
  String get _roleKey => role == RoleType.patient ? 'patient' : 'staff';

  @override
  void dispose() {
    emailCtrl.dispose();
    passCtrl.dispose();
    nameCtrl.dispose();
    icCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = emailCtrl.text.trim();
    final pass = passCtrl.text;

    if (email.isEmpty || !email.contains('@')) {
      _toast('Enter a valid email.');
      return;
    }
    if (pass.length < 6) {
      _toast('Password must be at least 6 characters.');
      return;
    }

    setState(() => loading = true);

    try {
      if (mode == AuthMode.register) {
        await _register(email, pass);
      } else {
        await _login(email, pass);
      }

      // ✅ Always go to "/" and let router redirect based on role
      if (!mounted) return;
      context.go('/');
    } catch (e) {
      _toast('Error: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _register(String email, String pass) async {
    final name = nameCtrl.text.trim();

    if (name.isEmpty) {
      _toast('Enter your name.');
      throw Exception('Name required');
    }

    // Patient requires IC
    String? icDigits;
    if (role == RoleType.patient) {
      icDigits = normalizeIc(icCtrl.text);
      if (!isValidIc(icDigits)) {
        _toast('Enter a valid IC (12 digits).');
        throw Exception('Invalid IC');
      }

      // Ensure IC unique
      final existing = await FirebaseFirestore.instance
          .collection('patientIndex')
          .doc(icDigits)
          .get();

      if (existing.exists) {
        _toast('This IC is already registered.');
        throw Exception('IC already registered');
      }
    }

    // Create auth account
    await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email,
      password: pass,
    );

    // Create Firestore user profile + patient index
    await FirestoreService.instance.createOrUpdateUser(
      role: _roleKey,
      name: name,
      icDigits: icDigits,
    );

    // Optional: immediately block staff registration (if you want staff only created by admin)
    // If you want that behavior, tell me and I’ll lock it down.
  }

  Future<void> _login(String email, String pass) async {
    await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email,
      password: pass,
    );

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _toast('Login failed.');
      throw Exception('Login failed');
    }

    // Load user profile
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();

    if (!doc.exists) {
      await FirebaseAuth.instance.signOut();
      _toast('No user profile found. Please register first.');
      throw Exception('No user profile found');
    }

    final data = doc.data()!;
    final savedRole = (data['role'] ?? '').toString();
    final disabled = (data['disabled'] ?? false) as bool;

    // ✅ Block disabled accounts
    if (disabled) {
      await FirebaseAuth.instance.signOut();
      _toast('This account is disabled. Please contact medical staff.');
      throw Exception('Account disabled');
    }

    // ✅ Prevent role mismatch
    if (savedRole != _roleKey) {
      await FirebaseAuth.instance.signOut();
      _toast('You selected "$_roleLabel" but this account is "$savedRole".');
      throw Exception('Role mismatch');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isRegister = mode == AuthMode.register;
    final isPatient = role == RoleType.patient;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: ListView(
                children: [
                  const SizedBox(height: 10),
                  Text(
                    'MMS',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Medication Management System',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 20),

                  // Role selector
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Choose Role',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _RoleChip(
                                  selected: role == RoleType.patient,
                                  icon: Icons.person_outline,
                                  title: 'Patient',
                                  subtitle: 'View schedule & reminders',
                                  onTap: loading
                                      ? null
                                      : () => setState(
                                          () => role = RoleType.patient),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _RoleChip(
                                  selected: role == RoleType.staff,
                                  icon: Icons.local_hospital_outlined,
                                  title: 'Medical Staff',
                                  subtitle: 'Prescriptions & management',
                                  onTap: loading
                                      ? null
                                      : () =>
                                          setState(() => role = RoleType.staff),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Login/Register selector
                  Row(
                    children: [
                      Expanded(
                        child: SegmentedButton<AuthMode>(
                          segments: const [
                            ButtonSegment(
                              value: AuthMode.login,
                              label: Text('Login'),
                              icon: Icon(Icons.login),
                            ),
                            ButtonSegment(
                              value: AuthMode.register,
                              label: Text('Register'),
                              icon: Icon(Icons.app_registration),
                            ),
                          ],
                          selected: {mode},
                          onSelectionChanged: loading
                              ? null
                              : (s) => setState(() => mode = s.first),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // Auth form
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${isRegister ? "Register" : "Login"} as $_roleLabel',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (isRegister) ...[
                            TextField(
                              controller: nameCtrl,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Full Name',
                                prefixIcon: Icon(Icons.badge_outlined),
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (isPatient) ...[
                              TextField(
                                controller: icCtrl,
                                keyboardType: TextInputType.number,
                                textInputAction: TextInputAction.next,
                                decoration: const InputDecoration(
                                  labelText: 'IC Number (12 digits)',
                                  prefixIcon: Icon(Icons.credit_card_outlined),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                          ],
                          TextField(
                            controller: emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: passCtrl,
                            obscureText: hidePass,
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                onPressed: loading
                                    ? null
                                    : () =>
                                        setState(() => hidePass = !hidePass),
                                icon: Icon(hidePass
                                    ? Icons.visibility
                                    : Icons.visibility_off),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: loading ? null : _submit,
                              icon: loading
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : Icon(isRegister
                                      ? Icons.app_registration
                                      : Icons.login),
                              label: Text(
                                loading
                                    ? 'Please wait…'
                                    : isRegister
                                        ? 'Create Account'
                                        : 'Login',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleChip extends StatelessWidget {
  const _RoleChip({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final border = selected
        ? BorderSide(color: Theme.of(context).colorScheme.primary, width: 2)
        : BorderSide(color: Theme.of(context).dividerColor);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.fromBorderSide(border),
        ),
        child: Row(
          children: [
            Icon(icon),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            if (selected) const Icon(Icons.check_circle_outline),
          ],
        ),
      ),
    );
  }
}
