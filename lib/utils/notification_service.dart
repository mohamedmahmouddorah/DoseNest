import 'dart:io';

import 'package:app_settings/app_settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../api/api_models.dart';
import '../localization/app_strings.dart';

/// Local dose reminders (parts 8/9).
///
/// Shows WhatsApp-style heads-up notifications (high-importance Android channel,
/// message category, sound/vibration) for scheduled medication doses.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const String _enabledKey = 'notifications_enabled';
  static const String channelId = 'dose_reminders';
  static const String channelName = 'Dose reminders';
  static const String channelDescription =
      'Reminders for scheduled medication doses.';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _timeZoneReady = false;

  bool get supportsScheduling =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);

  bool get supportsNotifications => !kIsWeb;

  Future<void> init() async {
    if (_initialized || kIsWeb) return;

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings(
      // Permission is requested explicitly from the Setup/Profile UI.
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: android,
      iOS: darwin,
      macOS: darwin,
    );

    try {
      await _plugin.initialize(settings: settings);
      await _configureAndroidChannel();
      _initialized = true;
    } catch (_) {
      // Plugin unavailable (tests/unsupported desktop) — keep app usable.
      _initialized = false;
    }
  }

  Future<void> _configureAndroidChannel() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    const channel = AndroidNotificationChannel(
      channelId,
      channelName,
      description: channelDescription,
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );
    await android.createNotificationChannel(channel);
  }

  Future<void> _ensureTimeZone() async {
    if (_timeZoneReady || !supportsScheduling) return;
    tz_data.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }
    _timeZoneReady = true;
  }

  Future<bool> isEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Default off until the user enables reminders/permission.
      return prefs.getBool(_enabledKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> areNotificationsAllowed() async {
    if (kIsWeb) return false;
    try {
      await init();
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        final enabled = await android?.areNotificationsEnabled();
        // null means unknown/unsupported here; don't block sending on old devices.
        return enabled ?? true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        final options = await ios?.checkPermissions();
        return options?.isEnabled ?? false;
      }
      if (defaultTargetPlatform == TargetPlatform.macOS) {
        final mac = _plugin.resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin>();
        final options = await mac?.checkPermissions();
        return options?.isEnabled ?? false;
      }
      return true;
    } catch (_) {
      // If we can't determine, don't force settings loop.
      return true;
    }
  }

  Future<void> setEnabled(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enabledKey, value);
    } catch (_) {
      // Ignore preference persistence failures.
    }
    if (!value) {
      await cancelAll();
    }
  }

  Future<void> openNotificationSettings() async {
    try {
      await AppSettings.openAppSettings(type: AppSettingsType.notification);
    } catch (_) {
      try {
        await AppSettings.openAppSettings();
      } catch (_) {
        // Ignore: settings cannot be opened on this platform.
      }
    }
  }

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    await init();

    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission();
      // Exact alarms may be denied separately; scheduling falls back to inexact.
      await android?.requestExactAlarmsPermission();
      return granted ?? true;
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      return await ios?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }

    if (defaultTargetPlatform == TargetPlatform.macOS) {
      final mac = _plugin.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      return await mac?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }

    return true;
  }

  NotificationDetails _doseDetails({
    required String title,
    required String body,
  }) {
    final android = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.max,
      priority: Priority.high,
      category: AndroidNotificationCategory.message,
      visibility: NotificationVisibility.public,
      playSound: true,
      enableVibration: true,
      ticker: body,
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: title,
        summaryText: 'DoseNest',
      ),
    );
    const darwin = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );
    return NotificationDetails(android: android, iOS: darwin, macOS: darwin);
  }

  Future<void> showTestNotification(AppStrings strings) async {
    if (kIsWeb) return;
    await init();
    if (!_initialized) return;
    final title = strings.text('reminderTestTitle');
    final body = strings.text('reminderTestBody');
    await _plugin.show(
      id: 999999,
      title: title,
      body: body,
      notificationDetails: _doseDetails(title: title, body: body),
      payload: 'test',
    );
  }


  Future<void> showDoseNow({
    required String medicineName,
    required String dosage,
    required String boxLabel,
  }) async {
    if (kIsWeb || !await isEnabled()) return;
    await init();
    if (!_initialized) return;
    final body = '$medicineName${dosage.isEmpty ? '' : ' • $dosage'}\n$boxLabel';
    const title = 'DoseNest';
    await _plugin.show(
      id: DateTime.now().millisecondsSinceEpoch.remainder(100000000),
      title: title,
      body: body,
      notificationDetails: _doseDetails(title: title, body: body),
      payload: 'dose_now',
    );
  }

  Future<void> cancelAll() async {
    if (kIsWeb || !_initialized) return;
    await _plugin.cancelAll();
  }

  /// Schedules weekly reminders for the given schedules.
  ///
  /// Each schedule produces one notification per selected weekday. IDs are
  /// deterministic so rescheduling replaces previous reminders.
  Future<int> syncSchedules({
    required List<Schedule> schedules,
    required Map<int, Assignment> assignmentsById,
    required Map<int, String> boxLabels,
    required String title,
  }) async {
    if (!supportsScheduling) return 0;
    await init();
    if (!_initialized) return 0;
    if (!await isEnabled()) {
      await cancelAll();
      return 0;
    }

    await _ensureTimeZone();
    await _plugin.cancelAll();

    var scheduledCount = 0;
    for (final schedule in schedules) {
      if (!schedule.isActive) continue;
      final assignment = assignmentsById[schedule.assignmentId];
      if (assignment == null || !assignment.isActive) continue;

      final parts = schedule.scheduledTime.split(':');
      if (parts.length < 2) continue;
      final hour = int.tryParse(parts[0]);
      final minute = int.tryParse(parts[1]);
      if (hour == null || minute == null) continue;

      final medicineName = assignment.medicationName.isEmpty
          ? 'Medicine'
          : assignment.medicationName;
      final dosage = assignment.medicationDosage;
      final boxLabel =
          boxLabels[assignment.boxNumber] ?? 'Box ${assignment.boxNumber}';
      final body =
          '$medicineName${dosage.isEmpty ? '' : ' • $dosage'}\n$boxLabel • ${schedule.scheduledTime}';

      for (final day in schedule.daysOfWeek.toSet()) {
        if (day < 1 || day > 7) continue;
        final id = _notificationId(schedule.id, day);
        final next = _nextForWeekday(day, hour, minute);
        try {
          await _plugin.zonedSchedule(
            id: id,
            title: title,
            body: body,
            scheduledDate: next,
            notificationDetails: _doseDetails(title: title, body: body),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
            payload: 'schedule:${schedule.id}:$day',
          );
          scheduledCount++;
        } catch (_) {
          // Ignore invalid/denied schedule requests; the rest still register.
        }
      }
    }
    return scheduledCount;
  }

  int _notificationId(int scheduleId, int dayOfWeek) {
    // Stable positive 32-bit id.
    return ((scheduleId.abs() % 100000) * 10) + dayOfWeek;
  }

  tz.TZDateTime _nextForWeekday(int weekday, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    while (scheduled.weekday != weekday || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
