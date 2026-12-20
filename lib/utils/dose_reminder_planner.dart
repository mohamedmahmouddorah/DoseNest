import 'package:timezone/timezone.dart' as tz;

import '../api/api_models.dart';

/// What a planned local reminder means.
///
/// * [before]   fires one minute before the scheduled dose time.
/// * [overdue]  fires one minute after the scheduled dose time and is skipped
///   for occurrences the patient already confirmed as taken.
enum DoseReminderKind { before, overdue }

class DoseReminder {
  const DoseReminder({
    required this.id,
    required this.kind,
    required this.time,
    required this.scheduleId,
    required this.medicineName,
    required this.dosage,
    required this.boxLabel,
    required this.scheduledTime,
  });

  final int id;
  final DoseReminderKind kind;
  final tz.TZDateTime time;
  final int scheduleId;
  final String medicineName;
  final String dosage;
  final String boxLabel;
  final String scheduledTime;

  String get body =>
      '$medicineName${dosage.isEmpty ? '' : ' • $dosage'}\n$boxLabel • $scheduledTime';
}

/// Pure planner for dose reminder notifications.
///
/// The API interprets every `HH:MM` schedule in `Africa/Cairo`. Planning the
/// reminders in the same timezone keeps them aligned with the ESP32 board,
/// whose open commands are generated for the same scheduled instant.
class DoseReminderPlanner {
  const DoseReminderPlanner._();

  static const String scheduleTimeZone = 'Africa/Cairo';
  static const int defaultHorizonDays = 30;
  static const int defaultMaxPerKind = 200;

  static const Duration beforeOffset = Duration(minutes: 1);
  static const Duration overdueOffset = Duration(minutes: 1);

  /// Deterministic 32-bit notification id for one occurrence.
  ///
  /// `typeBit` is 0 for [DoseReminderKind.before] and 1 for
  /// [DoseReminderKind.overdue] (the enum order matches).
  static int occurrenceId(
    int scheduleId,
    int year,
    int month,
    int day,
    DoseReminderKind kind,
  ) {
    final dayIndex =
        DateTime.utc(year, month, day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    final typeBit = kind == DoseReminderKind.before ? 0 : 1;
    return 1000000 +
        ((scheduleId.abs() % 10000) * 100000) +
        ((dayIndex % 1000) * 10) +
        typeBit;
  }

  static String occurrenceKey(int scheduleId, int year, int month, int day) =>
      '$scheduleId|${_ymd(year, month, day)}';

  /// Builds the upcoming reminders for all active schedules.
  ///
  /// Confirmed/taken dose logs cancel only the overdue reminder of their
  /// matching occurrence; the one-minute-before reminder is always planned.
  static List<DoseReminder> plan({
    required List<Schedule> schedules,
    required Map<int, Assignment> assignmentsById,
    required Map<int, String> boxLabels,
    required List<DoseLog> doseLogs,
    required tz.TZDateTime now,
    required tz.Location location,
    Map<int, MedicineBox> boxesByNumber = const <int, MedicineBox>{},
    int horizonDays = defaultHorizonDays,
    int maxPerKind = defaultMaxPerKind,
  }) {
    final taken = <String>{};
    for (final log in doseLogs) {
      final scheduleId = log.scheduleId;
      if (scheduleId == null) continue;
      if (!_isTakenDose(log, boxesByNumber)) continue;
      final local = tz.TZDateTime.from(log.scheduledAt.toUtc(), location);
      taken.add(occurrenceKey(scheduleId, local.year, local.month, local.day));
    }

    final planned = <DoseReminder>[];
    for (final schedule in schedules) {
      if (!schedule.isActive) continue;
      final assignment = assignmentsById[schedule.assignmentId];
      if (assignment == null || !assignment.isActive) continue;

      final parts = schedule.scheduledTime.split(':');
      if (parts.length < 2) continue;
      final hour = int.tryParse(parts[0]);
      final minute = int.tryParse(parts[1]);
      if (hour == null || minute == null) continue;
      if (hour < 0 || hour > 23 || minute < 0 || minute > 59) continue;

      final days = schedule.daysOfWeek.toSet();
      if (days.isEmpty) continue;

      final medicineName = assignment.medicationName.trim().isEmpty
          ? 'Medicine'
          : assignment.medicationName.trim();
      final dosage = assignment.medicationDosage.trim();
      final boxLabel =
          boxLabels[assignment.boxNumber] ?? 'Box ${assignment.boxNumber}';
      final scheduledTime =
          '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

      for (var offset = 0; offset < horizonDays; offset++) {
        final day = tz.TZDateTime(
          location,
          now.year,
          now.month,
          now.day + offset,
        );
        if (!days.contains(day.weekday)) continue;

        final ymd = _ymd(day.year, day.month, day.day);
        final startDate = assignment.startDate;
        if (startDate.isNotEmpty && ymd.compareTo(startDate) < 0) continue;
        final endDate = assignment.endDate;
        if (endDate != null &&
            endDate.isNotEmpty &&
            ymd.compareTo(endDate) > 0) {
          continue;
        }

        final occurrence = tz.TZDateTime(
          location,
          day.year,
          day.month,
          day.day,
          hour,
          minute,
        );
        final beforeTime = occurrence.subtract(beforeOffset);
        final overdueTime = occurrence.add(overdueOffset);
        final key = occurrenceKey(schedule.id, day.year, day.month, day.day);

        if (beforeTime.isAfter(now)) {
          planned.add(
            DoseReminder(
              id: occurrenceId(
                schedule.id,
                day.year,
                day.month,
                day.day,
                DoseReminderKind.before,
              ),
              kind: DoseReminderKind.before,
              time: beforeTime,
              scheduleId: schedule.id,
              medicineName: medicineName,
              dosage: dosage,
              boxLabel: boxLabel,
              scheduledTime: scheduledTime,
            ),
          );
        }

        if (overdueTime.isAfter(now) && !taken.contains(key)) {
          planned.add(
            DoseReminder(
              id: occurrenceId(
                schedule.id,
                day.year,
                day.month,
                day.day,
                DoseReminderKind.overdue,
              ),
              kind: DoseReminderKind.overdue,
              time: overdueTime,
              scheduleId: schedule.id,
              medicineName: medicineName,
              dosage: dosage,
              boxLabel: boxLabel,
              scheduledTime: scheduledTime,
            ),
          );
        }
      }
    }

    final selected = <DoseReminder>[];
    for (final kind in DoseReminderKind.values) {
      final list = planned.where((reminder) => reminder.kind == kind).toList()
        ..sort((a, b) {
          final byTime = a.time.compareTo(b.time);
          return byTime != 0 ? byTime : a.id.compareTo(b.id);
        });
      selected.addAll(list.take(maxPerKind));
    }
    selected.sort((a, b) {
      final byTime = a.time.compareTo(b.time);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    return List<DoseReminder>.unmodifiable(selected);
  }

  /// A dose is considered taken when the patient confirmed it in the app, or
  /// when the IoT board reports the box was opened and then closed/locked
  /// (hand detected). A box left UNLOCKED/RED means the board alarm timed out.
  static bool _isTakenDose(DoseLog log, Map<int, MedicineBox> boxesByNumber) {
    if (log.status == 'confirmed') return true;
    if (log.status != 'opened') return false;
    final box = boxesByNumber[log.boxNumber];
    if (box == null) return false;
    final lock = box.lockStatus.toUpperCase();
    final led = box.ledStatus.toUpperCase();
    if (lock == 'LOCKED' && (led == 'OFF' || led.isEmpty)) {
      return true;
    }
    return false;
  }

  static String _ymd(int year, int month, int day) =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';
}
