import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class PatientProfilePage extends StatefulWidget {
  const PatientProfilePage({super.key});

  @override
  State<PatientProfilePage> createState() => _PatientProfilePageState();
}

class _PatientProfilePageState extends State<PatientProfilePage> {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _medicalInfoCtrl = TextEditingController(); // optional notes

  bool _loadedOnce = false;
  bool _saving = false;

  // Change password controllers
  final _currentPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  bool _changingPass = false;
  bool _hideCurrent = true;
  bool _hideNew = true;

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _medicalInfoCtrl.dispose();
    _currentPassCtrl.dispose();
    _newPassCtrl.dispose();
    super.dispose();
  }

  String get _uid => _auth.currentUser!.uid;

  Future<void> _saveProfile() async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      final name = _nameCtrl.text.trim();
      final phone = _phoneCtrl.text.trim();
      final medicalInfo = _medicalInfoCtrl.text.trim();

      if (name.isEmpty) {
        _toast('Name is required.');
        return;
      }

      await _db.collection('users').doc(_uid).set({
        'name': name,
        'phone': phone,
        'medicalInfo': medicalInfo,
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
    if (_changingPass) return;

    final currentPass = _currentPassCtrl.text;
    final newPass = _newPassCtrl.text;

    if (currentPass.isEmpty) {
      _toast('Enter current password.');
      return;
    }
    if (newPass.length < 6) {
      _toast('New password must be at least 6 characters.');
      return;
    }

    setState(() => _changingPass = true);

    try {
      final user = _auth.currentUser;
      if (user == null) {
        _toast('Not logged in.');
        return;
      }

      final email = user.email;
      if (email == null || email.isEmpty) {
        _toast('No email found for this account.');
        return;
      }

      // Re-auth required before password change
      final cred = EmailAuthProvider.credential(email: email, password: currentPass);
      await user.reauthenticateWithCredential(cred);

      await user.updatePassword(newPass);

      _currentPassCtrl.clear();
      _newPassCtrl.clear();

      _toast('Password updated ✅');
    } on FirebaseAuthException catch (e) {
      // Common errors: wrong-password, too-many-requests, requires-recent-login
      _toast('Password change failed: ${e.code}');
    } catch (e) {
      _toast('Password change failed: $e');
    } finally {
      if (mounted) setState(() => _changingPass = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _auth.currentUser;
    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('My Profile')),
        body: const Center(child: Text('Not logged in.')),
      );
    }

    final email = user.email ?? '-';

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Profile'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              context.pop();
            } else {
              context.go('/patient');
            }
          },
        ),
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _db.collection('users').doc(_uid).snapshots(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }

          final data = snap.data?.data() ?? {};
          final name = (data['name'] ?? '').toString();
          final ic = (data['ic'] ?? '-').toString();
          final phone = (data['phone'] ?? '').toString();
          final medicalInfo = (data['medicalInfo'] ?? '').toString();

          // Load into controllers once (avoid cursor jump)
          if (!_loadedOnce) {
            _loadedOnce = true;
            _nameCtrl.text = name;
            _phoneCtrl.text = phone;
            _medicalInfoCtrl.text = medicalInfo;
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.person)),
                  title: Text(name.isEmpty ? '-' : name),
                  subtitle: Text('$email\nIC: $ic'),
                  isThreeLine: true,
                ),
              ),

              const SizedBox(height: 12),

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Edit Details', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Name',
                          prefixIcon: Icon(Icons.badge_outlined),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Phone / Contact (optional)',
                          prefixIcon: Icon(Icons.phone_outlined),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _medicalInfoCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Medical info (optional)',
                          hintText: 'e.g. Allergies, chronic conditions, notes…',
                          prefixIcon: Icon(Icons.notes_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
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

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Change Password', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _currentPassCtrl,
                        obscureText: _hideCurrent,
                        decoration: InputDecoration(
                          labelText: 'Current password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _hideCurrent = !_hideCurrent),
                            icon: Icon(_hideCurrent ? Icons.visibility : Icons.visibility_off),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _newPassCtrl,
                        obscureText: _hideNew,
                        decoration: InputDecoration(
                          labelText: 'New password (min 6 chars)',
                          prefixIcon: const Icon(Icons.lock_reset_outlined),
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _hideNew = !_hideNew),
                            icon: Icon(_hideNew ? Icons.visibility : Icons.visibility_off),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _changingPass ? null : _changePassword,
                        icon: _changingPass
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.key),
                        label: Text(_changingPass ? 'Updating…' : 'Update Password'),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Note: If you recently logged in a long time ago, Firebase may require re-login.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
