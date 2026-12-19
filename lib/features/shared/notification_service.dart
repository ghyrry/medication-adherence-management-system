import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _inited = false;

  static const String _channelId = 'mms_meds_v1';
  static const String _channelName = 'Medication Reminders';
  static const String _channelDesc = 'Reminders to take medication on time';

  static const String _prefsKey = 'mms_cached_med_schedule_v1';

  Future<void> init() async {
    if (_inited) return;

    if (kIsWeb) {
      _inited = true;
      return;
    }

    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kuala_Lumpur'));

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(initSettings);

    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    // Ensure channel exists
    await androidImpl?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDesc,
        importance: Importance.max,
      ),
    );

    // Android 13+ runtime permission
    await androidImpl?.requestNotificationsPermission();

    _inited = true;
  }

  NotificationDetails _details() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.max,
        priority: Priority.high,
      ),
    );
  }

  int _idFor(String rxId, String medId, String hhmm) {
    final s = '$rxId|$medId|$hhmm';
    return s.hashCode & 0x7fffffff;
  }

  tz.TZDateTime _nextInstanceOfTime(String hhmm) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts[0]) ?? 8;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, h, m);
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  Future<void> showNow() async {
    await init();
    if (kIsWeb) return;

    await _plugin.show(
      999999,
      'Test Notification',
      'If you see this, notifications are working.',
      _details(),
    );
  }

  Future<void> scheduleInSeconds({
    required int seconds,
    required String title,
    required String body,
  }) async {
    await init();
    if (kIsWeb) return;

    final when = tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds));
    await _zonedScheduleWithExactFallback(
      id: 999998,
      title: title,
      body: body,
      when: when,
      repeatDailyAtTime: false,
    );
  }

  Future<void> scheduleDailyMedReminder({
    required String rxId,
    required String medId,
    required String medName,
    required String dosage,
    required String hhmm,
  }) async {
    await init();
    if (kIsWeb) return;

    final id = _idFor(rxId, medId, hhmm);
    final when = _nextInstanceOfTime(hhmm);

    await _zonedScheduleWithExactFallback(
      id: id,
      title: 'Time to take: $medName',
      body: dosage.isNotEmpty ? 'Dosage: $dosage • $hhmm' : 'Scheduled $hhmm',
      when: when,
      repeatDailyAtTime: true,
    );
  }

  Future<void> _zonedScheduleWithExactFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
    required bool repeatDailyAtTime,
  }) async {
    // 1) Try EXACT first (best for locked screen)
    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        when,
        _details(),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents:
            repeatDailyAtTime ? DateTimeComponents.time : null,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
      return;
    } on PlatformException catch (e) {
      // exact alarms not allowed -> fallback to inexact
      if (e.code != 'exact_alarms_not_permitted') rethrow;
    }

    // 2) Fallback to INEXACT
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      when,
      _details(),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: repeatDailyAtTime ? DateTimeComponents.time : null,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  Future<void> cancelMedReminder({
    required String rxId,
    required String medId,
    required String hhmm,
  }) async {
    await init();
    if (kIsWeb) return;
    await _plugin.cancel(_idFor(rxId, medId, hhmm));
  }

  Future<void> cancelAllForMed({
    required String rxId,
    required String medId,
    required List<String> times,
  }) async {
    await init();
    if (kIsWeb) return;

    for (final t in times) {
      await cancelMedReminder(rxId: rxId, medId: medId, hhmm: t);
    }
  }

  // ============================
  // CACHE + RESTORE
  // ============================

  Future<void> saveScheduleToCacheAndSchedule(
      List<Map<String, dynamic>> items) async {
    await init();
    if (kIsWeb) return;

    final old = await _loadCachedItems();
    await _cancelItems(old);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(items));

    await _scheduleItems(items);
  }

  Future<void> restoreScheduleFromCacheAndSchedule() async {
    await init();
    if (kIsWeb) return;

    final items = await _loadCachedItems();
    if (items.isEmpty) return;

    await _scheduleItems(items);
  }

  Future<List<Map<String, dynamic>>> _loadCachedItems() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.trim().isEmpty) return [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _cancelItems(List<Map<String, dynamic>> items) async {
    for (final it in items) {
      final rxId = (it['rxId'] ?? '').toString();
      final medId = (it['medId'] ?? '').toString();
      final times = (it['times'] as List?)?.map((e) => e.toString()).toList() ??
          <String>[];

      if (rxId.isEmpty || medId.isEmpty) continue;
      for (final t in times) {
        await cancelMedReminder(rxId: rxId, medId: medId, hhmm: t);
      }
    }
  }

  Future<void> _scheduleItems(List<Map<String, dynamic>> items) async {
    for (final it in items) {
      final rxId = (it['rxId'] ?? '').toString();
      final medId = (it['medId'] ?? '').toString();
      final name = (it['name'] ?? '').toString();
      final dosage = (it['dosage'] ?? '').toString();
      final active = (it['active'] ?? true) as bool;

      final times = (it['times'] as List?)?.map((e) => e.toString()).toList() ??
          <String>[];

      if (rxId.isEmpty || medId.isEmpty) continue;

      if (!active) {
        await cancelAllForMed(rxId: rxId, medId: medId, times: times);
        continue;
      }

      for (final t in times) {
        await scheduleDailyMedReminder(
          rxId: rxId,
          medId: medId,
          medName: name,
          dosage: dosage,
          hhmm: t,
        );
      }
    }
  }
}
