import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class StaffProfilePage extends StatefulWidget {
  const StaffProfilePage({super.key});

  @override
  State<StaffProfilePage> createState() => _StaffProfilePageState();
}

class _StaffProfilePageState extends State<StaffProfilePage> {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _clinicCtrl = TextEditingController();

  final _currentPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  bool _saving = false;
  bool _changingPass = false;

  bool _hideCurrent = true;
  bool _hideNew = true;
  bool _hideConfirm = true;

  bool _loadedOnce = false;

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String? get _uid => _auth.currentUser?.uid;
  String get _email => _auth.currentUser?.email ?? '-';

  DocumentReference<Map<String, dynamic>> get _meRef =>
      _db.collection('users').doc(_uid);

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _clinicCtrl.dispose();
    _currentPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final uid = _uid;
    if (uid == null) return;

    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _toast('Name cannot be empty.');
      return;
    }

    setState(() => _saving = true);
    try {
      await _meRef.set({
        'name': name,
        'phone': _phoneCtrl.text.trim(),
        'clinic': _clinicCtrl.text.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _toast('Profile updated ✅');
    } catch (e) {
      _toast('Save failed: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePassword() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final currentPass = _currentPassCtrl.text;
    final newPass = _newPassCtrl.text;
    final confirm = _confirmPassCtrl.text;

    if (currentPass.isEmpty) {
      _toast('Enter your current password.');
      return;
    }
    if (newPass.length < 6) {
      _toast('New password must be at least 6 characters.');
      return;
    }
    if (newPass != confirm) {
      _toast('New password and confirm password do not match.');
      return;
    }

    setState(() => _changingPass = true);
    try {
      final email = user.email;
      if (email == null) {
        _toast('No email found for this account.');
        return;
      }

      // Re-authenticate required by Firebase to change password
      final cred = EmailAuthProvider.credential(email: email, password: currentPass);
      await user.reauthenticateWithCredential(cred);

      await user.updatePassword(newPass);

      _currentPassCtrl.clear();
      _newPassCtrl.clear();
      _confirmPassCtrl.clear();

      _toast('Password changed ✅');
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password') {
        _toast('Current password is wrong.');
      } else if (e.code == 'too-many-requests') {
        _toast('Too many attempts. Try again later.');
      } else if (e.code == 'requires-recent-login') {
        _toast('Please login again and retry.');
      } else {
        _toast('Password change failed: ${e.message ?? e.code}');
      }
    } catch (e) {
      _toast('Password change failed: $e');
    } finally {
      if (mounted) setState(() => _changingPass = false);
    }
  }

  Future<void> _logout() async {
    await _auth.signOut();
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    if (uid == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Staff Profile')),
        body: const Center(child: Text('Not logged in.')),
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _meRef.snapshots(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snap.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Staff Profile')),
            body: Center(child: Text('Error: ${snap.error}')),
          );
        }

        final data = snap.data?.data() ?? {};

        // Load once to avoid cursor jumping
        if (!_loadedOnce) {
          _loadedOnce = true;
          _nameCtrl.text = (data['name'] ?? '').toString();
          _phoneCtrl.text = (data['phone'] ?? '').toString();
          _clinicCtrl.text = (data['clinic'] ?? '').toString();
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Staff Profile'),
            leading: IconButton(
              tooltip: 'Back',
              onPressed: () => context.pop(),
              icon: const Icon(Icons.arrow_back),
            ),
            actions: [
              IconButton(
                tooltip: 'Logout',
                onPressed: _logout,
                icon: const Icon(Icons.logout),
              ),
            ],
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ListView(
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const CircleAvatar(child: Icon(Icons.local_hospital_outlined)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _email,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 4),
                                const Text('Role: Medical Staff'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Profile edit
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Edit Info', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Full Name',
                              prefixIcon: Icon(Icons.badge_outlined),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Phone (optional)',
                              prefixIcon: Icon(Icons.phone_outlined),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _clinicCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Clinic / Hospital (optional)',
                              prefixIcon: Icon(Icons.apartment_outlined),
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: _saving ? null : _saveProfile,
                            icon: _saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.save),
                            label: Text(_saving ? 'Saving…' : 'Save Profile'),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Change password
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Change Password', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 12),

                          TextField(
                            controller: _currentPassCtrl,
                            obscureText: _hideCurrent,
                            decoration: InputDecoration(
                              labelText: 'Current Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                onPressed: _changingPass
                                    ? null
                                    : () => setState(() => _hideCurrent = !_hideCurrent),
                                icon: Icon(_hideCurrent ? Icons.visibility : Icons.visibility_off),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          TextField(
                            controller: _newPassCtrl,
                            obscureText: _hideNew,
                            decoration: InputDecoration(
                              labelText: 'New Password',
                              prefixIcon: const Icon(Icons.lock_reset_outlined),
                              suffixIcon: IconButton(
                                onPressed: _changingPass
                                    ? null
                                    : () => setState(() => _hideNew = !_hideNew),
                                icon: Icon(_hideNew ? Icons.visibility : Icons.visibility_off),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          TextField(
                            controller: _confirmPassCtrl,
                            obscureText: _hideConfirm,
                            decoration: InputDecoration(
                              labelText: 'Confirm New Password',
                              prefixIcon: const Icon(Icons.check_circle_outline),
                              suffixIcon: IconButton(
                                onPressed: _changingPass
                                    ? null
                                    : () => setState(() => _hideConfirm = !_hideConfirm),
                                icon: Icon(_hideConfirm ? Icons.visibility : Icons.visibility_off),
                              ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          FilledButton.tonalIcon(
                            onPressed: _changingPass ? null : _changePassword,
                            icon: _changingPass
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.key_outlined),
                            label: Text(_changingPass ? 'Updating…' : 'Update Password'),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  OutlinedButton.icon(
                    onPressed: _logout,
                    icon: const Icon(Icons.logout),
                    label: const Text('Logout'),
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