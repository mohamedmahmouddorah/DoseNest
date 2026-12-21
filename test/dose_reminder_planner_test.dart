import 'package:dosenest/api/api_models.dart';
import 'package:dosenest/utils/dose_reminder_planner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  late tz.Location cairo;

  setUpAll(() {
    tz_data.initializeTimeZones();
    cairo = tz.getLocation('Africa/Cairo');
  });

  Assignment assignment({
    int id = 1,
    int boxNumber = 2,
    String startDate = '2026-12-01',
    String? endDate,
    String name = 'Metformin',
    String dosage = '500mg',
  }) {
    return Assignment(
      id: id,
      medicationId: 10,
      boxId: boxNumber,
      quantity: 30,
      startDate: startDate,
      endDate: endDate,
      isActive: true,
      medicationName: name,
      medicationDosage: dosage,
      boxNumber: boxNumber,
    );
  }

  Schedule schedule({
    int id = 5,
    int assignmentId = 1,
    String time = '12:00',
    List<int> days = const [7],
  }) {
    return Schedule(
      id: id,
      assignmentId: assignmentId,
      scheduledTime: time,
      daysOfWeek: days,
      isActive: true,
      boxNumber: 2,
      medicationName: 'Metformin',
      medicationDosage: '500mg',
    );
  }

  DoseLog log({
    required String status,
    required DateTime scheduledAt,
    int? scheduleId = 5,
  }) {
    return DoseLog(
      id: 1,
      boxNumber: 2,
      medicationName: 'Metformin',
      medicationDosage: '500mg',
      scheduledAt: scheduledAt,
      status: status,
      scheduleId: scheduleId,
    );
  }

  test('plans five minutes before and one minute after the dose time', () {
    final now = tz.TZDateTime(cairo, 2026, 12, 20, 10);
    final reminders = DoseReminderPlanner.plan(
      schedules: [schedule()],
      assignmentsById: {1: assignment()},
      boxLabels: const {2: 'Morning box'},
      doseLogs: const [],
      now: now,
      location: cairo,
      horizonDays: 1,
    );

    expect(reminders, hasLength(2));
    expect(reminders[0].kind, DoseReminderKind.before);
    expect(reminders[0].time, tz.TZDateTime(cairo, 2026, 12, 20, 11, 55));
    expect(reminders[0].id, isNot(reminders[1].id));
    expect(reminders[1].kind, DoseReminderKind.overdue);
    expect(reminders[1].time, tz.TZDateTime(cairo, 2026, 12, 20, 12, 1));
    expect(
      reminders[0].id,
      DoseReminderPlanner.occurrenceId(
        5,
        2026,
        12,
        20,
        DoseReminderKind.before,
      ),
    );
    expect(
      reminders[1].id,
      DoseReminderPlanner.occurrenceId(
        5,
        2026,
        12,
        20,
        DoseReminderKind.overdue,
      ),
    );
    expect(reminders[0].body, 'Metformin • 500mg\nMorning box • 12:00');
  });

  test('confirmed intake cancels only the overdue reminder', () {
    final now = tz.TZDateTime(cairo, 2026, 12, 20, 10);
    final doseTime = tz.TZDateTime(cairo, 2026, 12, 20, 12);

    List<DoseReminder> planFor(String status) => DoseReminderPlanner.plan(
      schedules: [schedule()],
      assignmentsById: {1: assignment()},
      boxLabels: const {2: 'Box 2'},
      doseLogs: [log(status: status, scheduledAt: doseTime.toUtc())],
      now: now,
      location: cairo,
      horizonDays: 1,
    );

    final confirmed = planFor('confirmed');
    expect(confirmed.map((r) => r.kind), [DoseReminderKind.before]);

    final pending = planFor('pending');
    expect(pending.map((r) => r.kind), [
      DoseReminderKind.before,
      DoseReminderKind.overdue,
    ]);

    final opened = planFor('opened');
    expect(opened.map((r) => r.kind), [
      DoseReminderKind.before,
      DoseReminderKind.overdue,
    ]);
  });

  test('closing a box does not confirm that the medicine was taken', () {
    final now = tz.TZDateTime(cairo, 2026, 12, 20, 10);
    final doseTime = tz.TZDateTime(cairo, 2026, 12, 20, 12);

    final reminders = DoseReminderPlanner.plan(
      schedules: [schedule()],
      assignmentsById: {1: assignment()},
      boxLabels: const {2: 'Box 2'},
      doseLogs: [log(status: 'opened', scheduledAt: doseTime.toUtc())],
      now: now,
      location: cairo,
      horizonDays: 1,
    );

    expect(reminders.map((r) => r.kind), [
      DoseReminderKind.before,
      DoseReminderKind.overdue,
    ]);
  });

  test(
    'opened dose keeps overdue reminder when board still shows alarm/missed',
    () {
      final now = tz.TZDateTime(cairo, 2026, 12, 20, 10);
      final doseTime = tz.TZDateTime(cairo, 2026, 12, 20, 12);
      final reminders = DoseReminderPlanner.plan(
        schedules: [schedule()],
        assignmentsById: {1: assignment()},
        boxLabels: const {2: 'Box 2'},
        doseLogs: [log(status: 'opened', scheduledAt: doseTime.toUtc())],
        now: now,
        location: cairo,
        horizonDays: 1,
      );

      expect(reminders.map((r) => r.kind), [
        DoseReminderKind.before,
        DoseReminderKind.overdue,
      ]);
    },
  );

  test('explicit taken or late status cancels the overdue reminder', () {
    final now = tz.TZDateTime(cairo, 2026, 12, 20, 10);
    final doseTime = tz.TZDateTime(cairo, 2026, 12, 20, 12);

    for (final status in ['taken', 'late']) {
      final reminders = DoseReminderPlanner.plan(
        schedules: [schedule()],
        assignmentsById: {1: assignment()},
        boxLabels: const {2: 'Box 2'},
        doseLogs: [log(status: status, scheduledAt: doseTime.toUtc())],
        now: now,
        location: cairo,
        horizonDays: 1,
      );

      expect(reminders.map((r) => r.kind), [DoseReminderKind.before]);
    }
  });

  test('confirmed log matches the scheduled Cairo date across midnight', () {
    final now = tz.TZDateTime(cairo, 2026, 12, 20, 22);
    final doseTime = tz.TZDateTime(cairo, 2026, 12, 21, 0, 0);
    final reminders = DoseReminderPlanner.plan(
      schedules: [
        schedule(time: '00:00', days: const [1]),
      ],
      assignmentsById: {1: assignment()},
      boxLabels: const {2: 'Box 2'},
      doseLogs: [log(status: 'confirmed', scheduledAt: doseTime.toUtc())],
      now: now,
      location: cairo,
      horizonDays: 2,
    );

    expect(reminders, hasLength(1));
    expect(reminders.single.kind, DoseReminderKind.before);
    expect(reminders.single.time, tz.TZDateTime(cairo, 2026, 12, 20, 23, 55));
  });

  test('past reminders are skipped and future start dates are respected', () {
    final now = tz.TZDateTime(cairo, 2026, 12, 20, 12, 30);
    final reminders = DoseReminderPlanner.plan(
      schedules: [
        schedule(days: const [7, 1]),
      ],
      assignmentsById: {1: assignment(startDate: '2026-12-21')},
      boxLabels: const {2: 'Box 2'},
      doseLogs: const [],
      now: now,
      location: cairo,
      horizonDays: 2,
    );

    // Today (20th) is before the start date; tomorrow (21st) is Monday.
    for (final reminder in reminders) {
      expect(reminder.time.year, 2026);
      expect(reminder.time.month, 12);
      expect(reminder.time.day, 21);
    }
    expect(reminders.map((r) => r.kind), [
      DoseReminderKind.before,
      DoseReminderKind.overdue,
    ]);
  });

  test('occurrence ids are valid positive 32-bit and stable', () {
    final ids = <int>{};
    for (final scheduleId in [1, 2, 9999]) {
      for (final day in [20, 21, 22]) {
        for (final kind in DoseReminderKind.values) {
          final id = DoseReminderPlanner.occurrenceId(
            scheduleId,
            2026,
            12,
            day,
            kind,
          );
          expect(id, greaterThan(0));
          expect(id, lessThanOrEqualTo(0x7fffffff));
          expect(ids.add(id), isTrue);
        }
      }
    }
  });
}
