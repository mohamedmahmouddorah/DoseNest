import 'package:flutter/material.dart';

import '../localization/app_strings.dart';

/// Small presentation helpers shared by the API-backed screens.
String clock(String value) =>
    value.length >= 5 ? value.substring(0, 5) : value;

String ymd(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String dateTimeLabel(BuildContext context, DateTime? value) {
  if (value == null) return '—';
  final local = MaterialLocalizations.of(context);
  return '${local.formatMediumDate(value)} • ${local.formatTimeOfDay(TimeOfDay.fromDateTime(value))}';
}

String statusLabel(AppStrings strings, String status) => switch (status) {
      'pending' => strings.text('pending'),
      'opened' => strings.text('opened'),
      'confirmed' => strings.text('confirmed'),
      'taken' => strings.text('confirmed'),
      'missed' => strings.text('missed'),
      'unconfirmed' => strings.text('unconfirmed'),
      'late' => strings.text('late'),
      'failed' => strings.text('failed'),
      _ => status,
    };

String weekdayLabel(AppStrings strings, int day) => switch (day) {
      1 => strings.text('mon'),
      2 => strings.text('tue'),
      3 => strings.text('wed'),
      4 => strings.text('thu'),
      5 => strings.text('fri'),
      6 => strings.text('sat'),
      7 => strings.text('sun'),
      _ => '$day',
    };

String daysLabel(AppStrings strings, List<int> days) {
  if (days.length == 7) return strings.text('everyDay');
  final sorted = [...days]..sort();
  return sorted.map((d) => weekdayLabel(strings, d)).join(' · ');
}

String lockLabel(AppStrings strings, String value) => switch (value) {
      'LOCKED' => strings.text('locked'),
      'UNLOCKED' => strings.text('unlocked'),
      _ => value,
    };
