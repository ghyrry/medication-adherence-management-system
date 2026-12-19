import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'firestore_service.dart';

/// Handles:
/// - requesting FCM permission
/// - saving token to Firestore users/{uid}.fcmToken
/// - updating token on refresh
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  final FirebaseMessaging _fm = FirebaseMessaging.instance;

  StreamSubscription<String>? _tokenSub;
  StreamSubscription<User?>? _authSub;

  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;

    // Ask notification permission (Android 13+ uses runtime too)
    await _fm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    // Ensure we always save token once user logs in
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) async {
      if (user == null) return;
      await _saveCurrentToken();
    });

    // Token refresh listener
    _tokenSub = _fm.onTokenRefresh.listen((_) async {
      await _saveCurrentToken();
    });
  }

  Future<void> _saveCurrentToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final token = await _fm.getToken();
    if (token == null || token.trim().isEmpty) return;

    await FirestoreService.instance.saveFcmToken(token);
  }

  Future<void> dispose() async {
    await _tokenSub?.cancel();
    await _authSub?.cancel();
    _tokenSub = null;
    _authSub = null;
    _started = false;
  }
}
