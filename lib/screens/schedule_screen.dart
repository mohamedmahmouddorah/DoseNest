import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_models.dart';
import '../api/dose_nest_api.dart';
import '../localization/app_strings.dart';
import '../theme/app_colors.dart';
import '../utils/box_preferences.dart';
import '../utils/formatters.dart';
import '../utils/app_tap_guard.dart';
import '../utils/notification_service.dart';
import '../widgets/app_ui.dart';
import '../widgets/auth_widgets.dart';

/// Design part 4 — Medication Schedule (stored in the REST API).
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({this.api, this.onDataChanged, super.key});

  final DoseNestApi? api;
  final VoidCallback? onDataChanged;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

typedef _ScheduleData = ({
  List<Assignment> assignments,
  List<Schedule> schedules,
});

class _ScheduleScreenState extends State<ScheduleScreen> {
  DoseNestApi get _api => widget.api ?? DoseNestApi.instance;

  List<Assignment> _assignments = const <Assignment>[];
  final Set<int> _updatingScheduleIds = <int>{};
  Map<int, String> _boxLabels = const <int, String>{};
  late Future<_ScheduleData> _future;
  AppStrings? _strings;
  bool _loadStarted = false;

  @override
  void initState() {
    super.initState();
    BoxPreferences.loadLabels().then((labels) {
      if (mounted) setState(() => _boxLabels = labels);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _strings = AppStrings.of(context);
    if (!_loadStarted) {
      _loadStarted = true;
      _future = _load();
    }
  }

  Future<_ScheduleData> _load() async {
    final results = await Future.wait<Object>(<Future<Object>>[
      _api.getAssignments(),
      _api.getSchedules(),
    ]);
    final assignments = results[0] as List<Assignment>;
    final schedules = results[1] as List<Schedule>;
    _assignments = assignments;

    // Reminder synchronization can involve many platform notification calls.
    // Do it in the background so it cannot keep the schedule screen loading.
    final strings = _strings;
    unawaited(
      _syncReminders(
        assignments,
        schedules,
        beforeTitle:
            strings?.text('doseReminderSoonTitle') ??
            'Your dose is due in 2 minutes',
        overdueTitle:
            strings?.text('doseReminderOverdueTitle') ??
            'You must take your medication now',
      ),
    );

    return (assignments: assignments, schedules: schedules);
  }

  Future<void> _syncReminders(
    List<Assignment> assignments,
    List<Schedule> schedules, {
    required String beforeTitle,
    required String overdueTitle,
  }) async {
    try {
      final logsPage = await _api.getDoseLogs(perPage: 100);
      // Keep local dose reminders in sync with the latest schedules.
      final boxLabels = <int, String>{
        ...await BoxPreferences.loadLabels(),
        ..._boxLabels,
      };
      for (final assignment in assignments) {
        boxLabels.putIfAbsent(
          assignment.boxNumber,
          () => 'Box ${assignment.boxNumber}',
        );
      }
      final assignmentById = {for (final a in assignments) a.id: a};
      await NotificationService.instance.syncSchedules(
        schedules: schedules,
        assignmentsById: assignmentById,
        boxLabels: boxLabels,
        beforeTitle: beforeTitle,
        overdueTitle: overdueTitle,
        doseLogs: logsPage.logs,
      );
    } catch (_) {
      // Reminder syncing is best-effort and must not block schedule display.
    }
  }

  void _refresh() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _onRefresh() async {
    _refresh();
    await _future;
  }

  Future<void> _openEditor(
    List<Assignment> assignments,
    Schedule? schedule,
  ) async {
    if (assignments.isEmpty) {
      showAppMessage(context, AppStrings.of(context).text('noAssignments'));
      return;
    }
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ScheduleForm(
        api: _api,
        assignments: assignments,
        boxLabels: _boxLabels,
        schedule: schedule,
      ),
    );
    if (saved == true && mounted) {
      _refresh();
      widget.onDataChanged?.call();
    }
  }

  Future<void> _toggle(Schedule schedule) async {
    if (!_updatingScheduleIds.add(schedule.id)) return;
    try {
      await _api.updateSchedule(
        schedule.id,
        schedule.copyWith(isActive: !schedule.isActive),
      );
      if (mounted) {
        _refresh();
        widget.onDataChanged?.call();
      }
    } catch (error) {
      if (mounted) showApiError(context, error);
    } finally {
      _updatingScheduleIds.remove(schedule.id);
    }
  }

  Future<void> _delete(Schedule schedule) async {
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(strings.text('confirmDeleteSchedule')),
        content: Text(
          '${schedule.medicationName} · ${clock(schedule.scheduledTime)}',
        ),
        actions: [
          TextButton(
            onPressed: AppTapGuard.protect(() => Navigator.pop(context, false)),
            child: Text(strings.text('cancel')),
          ),
          FilledButton(
            onPressed: AppTapGuard.protect(() => Navigator.pop(context, true)),
            child: Text(strings.text('delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _api.deleteSchedule(schedule.id);
      if (!mounted) return;
      showAppMessage(context, strings.text('deleted'));
      _refresh();
      widget.onDataChanged?.call();
    } catch (error) {
      if (mounted) showApiError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  strings.text('schedule'),
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: AppTapGuard.protect(
                  () => _openEditor(_assignments, null),
                ),
                icon: const Icon(Icons.add_rounded),
                label: Text(strings.text('addSchedule')),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<_ScheduleData>(
            future: _future,
            builder: (context, snapshot) {
              final schedules = snapshot.data?.schedules ?? const <Schedule>[];
              final assignments =
                  snapshot.data?.assignments ?? const <Assignment>[];
              return AppStateView(
                isLoading: snapshot.connectionState == ConnectionState.waiting,
                error: snapshot.hasError ? snapshot.error : null,
                isEmpty: schedules.isEmpty,
                emptyText: assignments.isEmpty
                    ? strings.text('noAssignments')
                    : strings.text('noSchedules'),
                onRetry: _refresh,
                child: RefreshIndicator(
                  onRefresh: _onRefresh,
                  child: ResponsiveGridList(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    header: Text(
                      strings.text('scheduleHint'),
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(
                          color: AppColors.muted(context),
                      ),
                    ),
                    itemCount: schedules.length,
                    itemBuilder: (context, index) {
                      final schedule = schedules[index];
                      return _ScheduleCard(
                        schedule: schedule,
                        boxLabel:
                            _boxLabels[schedule.boxNumber] ??
                            '${strings.text('box')} ${schedule.boxNumber}',
                        onEdit: () => _openEditor(assignments, schedule),
                        onDelete: () => _delete(schedule),
                        onToggle: () => _toggle(schedule),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({
    required this.schedule,
    required this.boxLabel,
    required this.onEdit,
    required this.onDelete,
    required this.onToggle,
  });

  final Schedule schedule;
  final String boxLabel;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final days = daysLabel(strings, schedule.daysOfWeek);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppColors.aqua.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.schedule_rounded,
                  color: AppColors.teal,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      schedule.medicationName.isEmpty
                          ? strings.text('medicineName')
                          : schedule.medicationName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '$boxLabel · ${schedule.medicationDosage}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: AppTapGuard.protect(onEdit),
                icon: const Icon(Icons.edit_outlined),
                color: AppColors.teal,
                tooltip: strings.text('edit'),
              ),
              IconButton(
                onPressed: AppTapGuard.protect(onDelete),
                icon: const Icon(Icons.delete_outline_rounded),
                color: AppColors.error,
                tooltip: strings.text('delete'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(
                label: clock(schedule.scheduledTime),
                color: AppColors.teal,
              ),
              StatusPill(label: days, color: AppColors.aqua),
            ],
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: schedule.isActive,
            onChanged: AppTapGuard.protectValue((_) => onToggle()),
            title: Text(
              strings.text('enabled'),
              style: theme.textTheme.bodyMedium,
            ),
            activeThumbColor: AppColors.teal,
          ),
        ],
      ),
    );
  }
}

class _ScheduleForm extends StatefulWidget {
  const _ScheduleForm({
    required this.api,
    required this.assignments,
    required this.boxLabels,
    this.schedule,
  });

  final DoseNestApi api;
  final List<Assignment> assignments;
  final Map<int, String> boxLabels;
  final Schedule? schedule;

  @override
  State<_ScheduleForm> createState() => _ScheduleFormState();
}

class _ScheduleFormState extends State<_ScheduleForm> {
  final _formKey = GlobalKey<FormState>();
  late int _assignmentId;
  late String _time;
  late Set<int> _days;
  late bool _isActive;
  bool _busy = false;

  static const List<int> _allDays = [1, 2, 3, 4, 5, 6, 7];

  @override
  void initState() {
    super.initState();
    final schedule = widget.schedule;
    _assignmentId = schedule?.assignmentId ?? widget.assignments.first.id;
    _time = schedule == null ? '08:00' : clock(schedule.scheduledTime);
    _days = schedule == null ? {..._allDays} : schedule.daysOfWeek.toSet();
    _isActive = schedule?.isActive ?? true;
  }

  Future<void> _pickTime() async {
    final parts = _time.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts.firstOrNull ?? '') ?? 8,
        minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _time =
          '${picked.hour.toString().padLeft(2, '0')}:'
          '${picked.minute.toString().padLeft(2, '0')}';
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!_formKey.currentState!.validate()) return;
    final strings = AppStrings.of(context);
    setState(() => _busy = true);
    try {
      final schedule = Schedule(
        id: widget.schedule?.id ?? 0,
        assignmentId: _assignmentId,
        scheduledTime: _time,
        daysOfWeek: _days.toList()..sort(),
        isActive: _isActive,
      );
      if (widget.schedule == null) {
        await widget.api.createSchedule(schedule);
      } else {
        await widget.api.updateSchedule(widget.schedule!.id, schedule);
      }
      if (!mounted) return;
      showAppMessage(context, strings.text('saved'));
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showApiError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border(context),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  widget.schedule == null
                      ? strings.text('addSchedule')
                      : strings.text('editSchedule'),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  strings.text('scheduleHint'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.muted(context),
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  initialValue: _assignmentId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: strings.text('medicineName'),
                    prefixIcon: const Icon(Icons.medication_rounded),
                  ),
                  items: [
                    for (final assignment in widget.assignments)
                      DropdownMenuItem<int>(
                        value: assignment.id,
                        child: Text(
                          assignment.medicationName.isNotEmpty
                              ? '${assignment.medicationName} · ${widget.boxLabels[assignment.boxNumber] ?? '${strings.text('box')} ${assignment.boxNumber}'}'
                              : widget.boxLabels[assignment.boxNumber] ??
                                    '${strings.text('box')} ${assignment.boxNumber}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _assignmentId = value ?? _assignmentId),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: AppTapGuard.protect(_pickTime),
                  icon: const Icon(Icons.access_time_rounded),
                  label: Text('${strings.text('time')}: $_time'),
                ),
                const SizedBox(height: 16),
                Text(
                  strings.text('days'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final day in _allDays)
                      FilterChip(
                        label: Text(weekdayLabel(strings, day)),
                        selected: _days.contains(day),
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _days.add(day);
                            } else {
                              _days.remove(day);
                            }
                          });
                        },
                      ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _isActive,
                  onChanged: AppTapGuard.protectValue(
                    (value) => setState(() => _isActive = value),
                  ),
                  title: Text(strings.text('enabled')),
                  activeThumbColor: AppColors.teal,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: AppTapGuard.protect(
                          _busy ? null : () => Navigator.pop(context, false),
                        ),
                        child: Text(strings.text('cancel')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: AppTapGuard.protect(_busy ? null : _save),
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(strings.text('save')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
