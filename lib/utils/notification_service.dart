import 'dart:async';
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
import 'dose_reminder_planner.dart';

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
  Future<void> _queue = Future<void>.value();
  String? _lastSyncKey;
  int _lastSyncCount = 0;
  DateTime? _lastSyncAt;

  Future<T> _serialized<T>(Future<T> Function() operation) {
    final completer = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        completer.complete(await operation());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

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
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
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
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final enabled = await android?.areNotificationsEnabled();
        // null means unknown/unsupported here; don't block sending on old devices.
        return enabled ?? true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final options = await ios?.checkPermissions();
        return options?.isEnabled ?? false;
      }
      if (defaultTargetPlatform == TargetPlatform.macOS) {
        final mac = _plugin
            .resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin
            >();
        final options = await mac?.checkPermissions();
        return options?.isEnabled ?? false;
      }
      return true;
    } catch (_) {
      // If we can't determine, don't force settings loop.
      return true;
    }
  }

  Future<void> setEnabled(bool value) {
    return _serialized(() async {
      _lastSyncKey = null;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_enabledKey, value);
      } catch (_) {
        // Ignore preference persistence failures.
      }
      if (!value) {
        await cancelAll();
      }
    });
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
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final granted = await android?.requestNotificationsPermission();
      // Exact alarms may be denied separately; scheduling falls back to inexact.
      await android?.requestExactAlarmsPermission();
      return granted ?? true;
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await ios?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }

    if (defaultTargetPlatform == TargetPlatform.macOS) {
      final mac = _plugin
          .resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin
          >();
      return await mac?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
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
    final body =
        '$medicineName${dosage.isEmpty ? '' : ' • $dosage'}\n$boxLabel';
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

  tz.Location _scheduleLocation() {
    try {
      return tz.getLocation(DoseReminderPlanner.scheduleTimeZone);
    } catch (_) {
      return tz.local;
    }
  }

  Future<AndroidScheduleMode> _resolveAndroidScheduleMode() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return AndroidScheduleMode.inexactAllowWhileIdle;
    }
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final exact = await android?.canScheduleExactNotifications();
      if (exact ?? false) {
        return AndroidScheduleMode.exactAllowWhileIdle;
      }
    } catch (_) {
      // Fall through to inexact scheduling.
    }
    return AndroidScheduleMode.inexactAllowWhileIdle;
  }

  Future<void> _scheduleZoned({
    required int id,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required String title,
    required String body,
    required String payload,
  }) async {
    final preferred = await _resolveAndroidScheduleMode();
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: notificationDetails,
        androidScheduleMode: preferred,
        payload: payload,
      );
    } catch (_) {
      if (preferred == AndroidScheduleMode.inexactAllowWhileIdle) rethrow;
      // Exact alarms may be revoked between the check and the schedule call.
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: notificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
    }
  }

  /// Schedules dose reminders aligned with the ESP32 board:
  ///
  /// * one minute before each scheduled dose time (always), and
  /// * one minute after it, cancelled when the dose is confirmed in the app or
  ///   detected as taken by the IoT board (box opened then closed/locked).
  ///
  /// Reminders are planned in `Africa/Cairo`, the same timezone the API uses
  /// to generate board commands, for a rolling horizon. Rescheduling replaces
  /// only pending reminders, so an already displayed reminder stays visible.
  Future<int> syncSchedules({
    required List<Schedule> schedules,
    required Map<int, Assignment> assignmentsById,
    required Map<int, String> boxLabels,
    required String beforeTitle,
    required String overdueTitle,
    List<DoseLog> doseLogs = const <DoseLog>[],
    List<MedicineBox> boxes = const <MedicineBox>[],
  }) {
    return _serialized(
      () => _syncSchedulesNow(
        schedules: schedules,
        assignmentsById: assignmentsById,
        boxLabels: boxLabels,
        beforeTitle: beforeTitle,
        overdueTitle: overdueTitle,
        doseLogs: doseLogs,
        boxes: boxes,
      ),
    );
  }

  Future<int> _syncSchedulesNow({
    required List<Schedule> schedules,
    required Map<int, Assignment> assignmentsById,
    required Map<int, String> boxLabels,
    required String beforeTitle,
    required String overdueTitle,
    required List<DoseLog> doseLogs,
    required List<MedicineBox> boxes,
  }) async {
    if (!supportsScheduling) return 0;
    await init();
    if (!_initialized) return 0;
    if (!await isEnabled()) {
      _lastSyncKey = null;
      await cancelAll();
      return 0;
    }

    final syncKey = _buildSyncKey(
      schedules: schedules,
      assignmentsById: assignmentsById,
      boxLabels: boxLabels,
      doseLogs: doseLogs,
      boxes: boxes,
      beforeTitle: beforeTitle,
      overdueTitle: overdueTitle,
    );
    final lastSyncAt = _lastSyncAt;
    if (syncKey == _lastSyncKey &&
        lastSyncAt != null &&
        DateTime.now().difference(lastSyncAt) < const Duration(minutes: 30)) {
      return _lastSyncCount;
    }

    await _ensureTimeZone();
    final location = _scheduleLocation();
    final now = tz.TZDateTime.now(location);
    final reminders = DoseReminderPlanner.plan(
      schedules: schedules,
      assignmentsById: assignmentsById,
      boxLabels: boxLabels,
      doseLogs: doseLogs,
      now: now,
      location: location,
      boxesByNumber: {for (final box in boxes) box.boxNumber: box},
    );

    try {
      await _plugin.cancelAllPendingNotifications();
    } catch (_) {
      // Older/simpler platforms may not expose pending-only cancellation.
    }

    var scheduledCount = 0;
    for (final reminder in reminders) {
      final title = reminder.kind == DoseReminderKind.before
          ? beforeTitle
          : overdueTitle;
      final body = reminder.body;
      final payload = reminder.kind == DoseReminderKind.before
          ? 'schedule:${reminder.scheduleId}:before'
          : 'schedule:${reminder.scheduleId}:overdue';
      try {
        await _scheduleZoned(
          id: reminder.id,
          scheduledDate: reminder.time,
          title: title,
          body: body,
          notificationDetails: _doseDetails(title: title, body: body),
          payload: payload,
        );
        scheduledCount++;
      } catch (_) {
        // Ignore invalid/denied schedule requests; the rest still register.
      }
    }
    _lastSyncKey = syncKey;
    _lastSyncCount = scheduledCount;
    _lastSyncAt = DateTime.now();
    return scheduledCount;
  }

  String _buildSyncKey({
    required List<Schedule> schedules,
    required Map<int, Assignment> assignmentsById,
    required Map<int, String> boxLabels,
    required List<DoseLog> doseLogs,
    required List<MedicineBox> boxes,
    required String beforeTitle,
    required String overdueTitle,
  }) {
    final buffer = StringBuffer()
      ..write(beforeTitle)
      ..write('|')
      ..write(overdueTitle)
      ..write('|');
    final sortedSchedules = [...schedules]
      ..sort((a, b) => a.id.compareTo(b.id));
    for (final schedule in sortedSchedules) {
      final days = [...schedule.daysOfWeek]..sort();
      buffer.write(
        'S${schedule.id},${schedule.assignmentId},${schedule.scheduledTime},'
        '${days.join(':')},${schedule.isActive};',
      );
    }
    final assignmentIds = assignmentsById.keys.toList()..sort();
    for (final id in assignmentIds) {
      final a = assignmentsById[id]!;
      buffer.write(
        'A${a.id},${a.boxNumber},${a.startDate},${a.endDate},'
        '${a.isActive},${a.medicationName},${a.medicationDosage};',
      );
    }
    final labelNumbers = boxLabels.keys.toList()..sort();
    for (final number in labelNumbers) {
      buffer.write('B$number=${boxLabels[number]};');
    }
    final sortedBoxes = [...boxes]
      ..sort((a, b) => a.boxNumber.compareTo(b.boxNumber));
    for (final box in sortedBoxes) {
      buffer.write(
        'BX${box.boxNumber},${box.lockStatus},${box.ledStatus},${box.status};',
      );
    }
    final relevant =
        doseLogs
            .where(
              (log) =>
                  log.status == 'confirmed' ||
                  log.status == 'opened' ||
                  log.status == 'pending',
            )
            .toList()
          ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    for (final log in relevant) {
      buffer.write(
        'L${log.scheduleId}@${log.scheduledAt.toUtc().millisecondsSinceEpoch}=${log.status}/${log.boxNumber};',
      );
    }
    return buffer.toString();
  }

  /// Cancels the one-minute-after reminder for a dose that was taken.
  ///
  /// Used after explicit app confirmation. IoT-detected intake is handled by
  /// the next schedule sync, which reads box/lock state reported by the board.
  Future<void> cancelOverdueReminder({
    required int scheduleId,
    required DateTime scheduledAt,
  }) {
    return _serialized(() async {
      if (!supportsScheduling) return;
      await init();
      if (!_initialized) return;
      await _ensureTimeZone();
      final location = _scheduleLocation();
      final occurrence = tz.TZDateTime.from(scheduledAt.toUtc(), location);
      final id = DoseReminderPlanner.occurrenceId(
        scheduleId,
        occurrence.year,
        occurrence.month,
        occurrence.day,
        DoseReminderKind.overdue,
      );
      try {
        await _plugin.cancel(id: id);
      } catch (_) {
        // Cancellation is best-effort; the next sync skips confirmed doses.
      }
      _lastSyncKey = null;
    });
  }
}
