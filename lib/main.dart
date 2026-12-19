import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'app_router.dart';
import 'firebase_options.dart';
import 'features/shared/notification_service.dart';
import 'features/shared/push_service.dart';

/// 🔥 REQUIRED: background handler must be TOP-LEVEL
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Firebase must be initialized again in background isolate
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Optional: log for debugging
  // print('BG message received: ${message.messageId}');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 🔥 MUST be registered BEFORE runApp
  FirebaseMessaging.onBackgroundMessage(
    firebaseMessagingBackgroundHandler,
  );

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
  };

  runZonedGuarded(() async {
    await _initFirebaseSafely();

    // Local notifications (still useful when app alive)
    await NotificationService.instance.init();

    // FCM foreground + token handling
    await PushService.instance.start();

    runApp(const MMSApp());
  }, (error, stack) {
    runApp(StartupErrorApp(error: error, stack: stack));
  });
}

Future<void> _initFirebaseSafely() async {
  try {
    if (Firebase.apps.isNotEmpty) {
      Firebase.app();
      return;
    }
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on FirebaseException catch (e) {
    if (e.code == 'duplicate-app') {
      Firebase.app();
      return;
    }
    rethrow;
  }
}

class MMSApp extends StatelessWidget {
  const MMSApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'MMS',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF3F51B5),
      ),
      routerConfig: appRouter,
    );
  }
}

class StartupErrorApp extends StatelessWidget {
  final Object error;
  final StackTrace stack;

  const StartupErrorApp({
    super.key,
    required this.error,
    required this.stack,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(title: const Text('Startup Error')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            child: SelectableText(
              'App failed to start:\n\n$error\n\n--- STACK ---\n$stack',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
      ),
    );
  }
}
