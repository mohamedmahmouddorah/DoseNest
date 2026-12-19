import 'package:flutter/material.dart';

/// Client-side schedule planning.
///
/// Dose Nest stores fixed `HH:MM` schedules; it has no native interval field.
/// Interval mode therefore expands a first dose time into the equivalent fixed
/// slots for one day (e.g. 10:00 every 8h -> 10:00, 18:00, 02:00).
enum ScheduleMode { fixed, interval }

class SchedulePlan {
  const SchedulePlan({
    required this.times,
    required this.daysOfWeek,
    required this.firstDoseDate,
  });

  final List<String> times;
  final List<int> daysOfWeek;
  final DateTime firstDoseDate;
}

List<String> expandInterval(String firstTime, int hours) {
  final parsed = _parse(firstTime);
  if (parsed == null || hours < 1 || hours > 23) return <String>[];

  final slots = <String>{};
  var minutes = parsed.hour * 60 + parsed.minute;
  final step = hours * 60;
  for (var i = 0; i < (24 * 60) ~/ step + 1; i++) {
    slots.add(_format(minutes ~/ 60, minutes % 60));
    if (slots.length >= 24) break;
    minutes = (minutes + step) % (24 * 60);
  }
  final sorted = slots.toList()..sort();
  return List<String>.unmodifiable(sorted);
}

List<String> normalizeTimes(Iterable<String> times) {
  final cleaned = <String>{};
  for (final time in times) {
    final parsed = _parse(time);
    if (parsed != null) {
      cleaned.add(_format(parsed.hour, parsed.minute));
    }
  }
  final sorted = cleaned.toList()..sort();
  return List<String>.unmodifiable(sorted);
}

({int hour, int minute})? _parse(String value) {
  final parts = value.split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return (hour: hour, minute: minute);
}

String _format(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

String formatTime(TimeOfDay time) => _format(time.hour, time.minute);
