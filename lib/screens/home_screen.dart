import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_models.dart';
import '../api/dose_nest_api.dart';
import '../localization/app_strings.dart';
import '../screens/medicine_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/schedule_screen.dart';
import '../theme/app_theme.dart';
import '../utils/box_preferences.dart';
import '../utils/app_tap_guard.dart';
import '../utils/formatters.dart';
import '../utils/notification_service.dart';
import '../widgets/app_ui.dart';
import '../widgets/auth_widgets.dart';

/// Main app screen shown after sign-in (Design: endapp / screen 5).
///
/// Firebase is used only for the signed-in user. Box status, dose logs and
/// intake confirmations come from the Dose Nest REST API.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.user,
    required this.onSignOut,
    required this.themeMode,
    required this.locale,
    required this.onThemeModeChanged,
    required this.onLocaleChanged,
    this.api,
    super.key,
  });

  final User user;
  final Future<void> Function() onSignOut;
  final ThemeMode themeMode;
  final Locale? locale;
  final Future<void> Function(ThemeMode mode) onThemeModeChanged;
  final Future<void> Function(Locale? locale) onLocaleChanged;

  /// Injectable for widget tests. Defaults to the app-wide API singleton.
  final DoseNestApi? api;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

typedef _DashboardData = ({
  List<MedicineBox> boxes,
  List<Assignment> assignments,
  List<Schedule> schedules,
  DeviceStatus device,
  DoseLogPage logs,
  DateTime lastUpdated,
});

class _NextDose {
  const _NextDose({
    required this.medicationName,
    required this.medicationDosage,
    required this.boxLabel,
    required this.scheduledAt,
    this.log,
  });

  final String medicationName;
  final String medicationDosage;
  final String boxLabel;
  final DateTime scheduledAt;
  final DoseLog? log;
}

_NextDose? _findNextDose({
  required List<DoseLog> logs,
  required List<Assignment> assignments,
  required List<Schedule> schedules,
  required Map<int, String> boxLabels,
  required DateTime now,
}) {
  final confirmableLogs = logs.where((log) => log.canConfirm).toList()
    ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
  if (confirmableLogs.isNotEmpty) {
    final log = confirmableLogs.first;
    return _NextDose(
      medicationName: log.medicationName,
      medicationDosage: log.medicationDosage,
      boxLabel: log.boxNumber > 0
          ? boxLabels[log.boxNumber] ?? 'Box ${log.boxNumber}'
          : 'Box',
      scheduledAt: log.scheduledAt,
      log: log,
    );
  }

  final assignmentById = {
    for (final assignment in assignments) assignment.id: assignment,
  };
  _NextDose? next;
  for (final schedule in schedules) {
    if (!schedule.isActive) continue;
    final assignment = assignmentById[schedule.assignmentId];
    if (assignment == null || !assignment.isActive) continue;

    final parts = schedule.scheduledTime.split(':');
    if (parts.length < 2) continue;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null ||
        hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      continue;
    }
    if (schedule.daysOfWeek.isEmpty) continue;

    final startDate = _parseDateOnly(assignment.startDate);
    final endDate = _parseDateOnly(assignment.endDate);
    for (var offset = 0; offset <= 7; offset++) {
      final day = DateTime(now.year, now.month, now.day + offset);
      if (!schedule.daysOfWeek.contains(day.weekday)) continue;
      final dateOnly = DateTime(day.year, day.month, day.day);
      if (startDate != null && dateOnly.isBefore(startDate)) continue;
      if (endDate != null && dateOnly.isAfter(endDate)) continue;

      final occurrence = DateTime(day.year, day.month, day.day, hour, minute);
      if (occurrence.isBefore(now)) continue;
      if (next != null && !occurrence.isBefore(next.scheduledAt)) continue;

      final boxNumber =
          assignment.boxNumber > 0 ? assignment.boxNumber : schedule.boxNumber;
      next = _NextDose(
        medicationName: assignment.medicationName.trim().isNotEmpty
            ? assignment.medicationName
            : schedule.medicationName,
        medicationDosage: assignment.medicationDosage.trim().isNotEmpty
            ? assignment.medicationDosage
            : schedule.medicationDosage,
        boxLabel: boxNumber > 0
            ? boxLabels[boxNumber] ?? 'Box $boxNumber'
            : 'Box',
        scheduledAt: occurrence,
      );
      break;
    }
  }
  return next;
}

DateTime? _parseDateOnly(String? value) {
  if (value == null || value.length < 10) return null;
  final year = int.tryParse(value.substring(0, 4));
  final month = int.tryParse(value.substring(5, 7));
  final day = int.tryParse(value.substring(8, 10));
  if (year == null || month == null || day == null) return null;
  return DateTime(year, month, day);
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _tabIndex = 0;
  int _scheduleRevision = 0;
  int _medicineRevision = 0;
  int _loadRequestId = 0;
  String? _displayNameOverride;
  _DashboardData? _lastDashboard;
  Timer? _dashboardTimer;
  _DashboardData? _dashboardData;
  bool _refreshInProgress = false;
  Map<int, String> _boxLabels = const <int, String>{};
  final Set<int> _confirmingDoseIds = <int>{};
  DoseNestApi get _api => widget.api ?? DoseNestApi.instance;

  late Future<_DashboardData> _future;
  AppStrings? _strings;
  bool _loadStarted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    BoxPreferences.loadLabels().then((labels) {
      if (mounted) setState(() => _boxLabels = labels);
    });
    _dashboardTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && _tabIndex == 0) _refresh();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybePromptNotifications();
    });
  }

  @override
  void dispose() {
    _dashboardTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _loadStarted) {
      _refresh();
    }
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

  Future<void> _maybePromptNotifications() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final prompted = prefs.getBool('notification_prompt_shown') ?? false;
      if (prompted || !mounted) return;
      await prefs.setBool('notification_prompt_shown', true);
      if (!mounted) return;

      final strings = AppStrings.of(context);
      final allow = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(strings.text('notificationPromptTitle')),
          content: Text(strings.text('notificationPromptBody')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(strings.text('later')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(strings.text('allow')),
            ),
          ],
        ),
      );

      if (allow != true || !mounted) return;
      final service = NotificationService.instance;
      await service.init();
      final granted = await service.areNotificationsAllowed();
      if (granted) {
        await service.setEnabled(true);
        if (!mounted) return;
        _refresh();
        await service.showTestNotification(strings);
      } else {
        // Open notification settings directly (no system permission dialog).
        await service.openNotificationSettings();
      }
    } catch (_) {
      // Prompt is best-effort and must not block the dashboard.
    }
  }

  Future<_DashboardData> _load() async {
    final requestId = ++_loadRequestId;
    final results = await Future.wait<Object>(<Future<Object>>[
      _api.getBoxes(),
      _api.getDoseLogs(perPage: 50),
      _api.getAssignments(),
      _api.getSchedules(),
    ]);
    final boxData =
        results[0] as ({List<MedicineBox> boxes, DeviceStatus device});
    final assignments = results[2] as List<Assignment>;
    final schedules = results[3] as List<Schedule>;

    final data = (
      boxes: boxData.boxes,
      assignments: assignments,
      schedules: schedules,
      device: boxData.device,
      logs: results[1] as DoseLogPage,
      lastUpdated: DateTime.now(),
    );
    if (mounted) _dashboardData = data;
    if (mounted && requestId == _loadRequestId) {
      setState(() => _lastDashboard = data);
    }

    // Native notification scheduling may take much longer than the API calls.
    // Keep it off the dashboard's critical loading path.
    final strings = _strings;
    unawaited(
      _syncDashboardReminders(
        boxes: boxData.boxes,
        assignments: assignments,
        schedules: schedules,
        logs: (results[1] as DoseLogPage).logs,
        beforeTitle:
            strings?.text('doseReminderSoonTitle') ??
            'Your dose is due in 2 minutes',
        overdueTitle:
            strings?.text('doseReminderOverdueTitle') ??
            'You must take your medication now',
      ),
    );
    return data;
  }

  Future<void> _syncDashboardReminders({
    required List<MedicineBox> boxes,
    required List<Assignment> assignments,
    required List<Schedule> schedules,
    required List<DoseLog> logs,
    required String beforeTitle,
    required String overdueTitle,
  }) async {
    try {
      final storedLabels = await BoxPreferences.loadLabels();
      final boxLabels = <int, String>{..._boxLabels, ...storedLabels};
      for (final box in boxes) {
        boxLabels.putIfAbsent(box.boxNumber, () => 'Box ${box.boxNumber}');
      }
      final assignmentById = {for (final a in assignments) a.id: a};
      await NotificationService.instance.syncSchedules(
        schedules: schedules,
        assignmentsById: assignmentById,
        boxLabels: boxLabels,
        beforeTitle: beforeTitle,
        overdueTitle: overdueTitle,
        doseLogs: logs,
      );
    } catch (_) {
      // Reminder syncing is best-effort and must not block dashboard display.
    }
  }

  void _refresh() {
    unawaited(_refreshData());
  }

  Future<void> _refreshData() async {
    if (_refreshInProgress) return;

    if (_dashboardData == null) {
      if (mounted) setState(() => _future = _load());
      return;
    }

    _refreshInProgress = true;
    try {
      final data = await _load();
      if (mounted) setState(() => _dashboardData = data);
    } catch (_) {
      // Keep the current dashboard visible if a background refresh fails.
    } finally {
      _refreshInProgress = false;
    }
  }

  Future<void> _confirmDose(DoseLog log) async {
    if (!_confirmingDoseIds.add(log.id)) return;
    final strings = AppStrings.of(context);
    setState(() {});
    try {
      final confirmedLog = await _api.confirmDose(log.id);
      if (!mounted) return;
      _replaceDoseLog(confirmedLog);
      _cancelDoseReminder(
        confirmedLog.scheduleId == null ? log : confirmedLog,
      );
      showAppMessage(context, strings.text('saved'));
      _refreshPhysicalStatusAfterConfirm(log.boxNumber);
    } catch (error) {
      if (mounted) showApiError(context, error);
    } finally {
      _confirmingDoseIds.remove(log.id);
      if (mounted) setState(() {});
    }
  }

  void _replaceDoseLog(DoseLog updatedLog) {
    _DashboardData? replace(_DashboardData? data) {
      if (data == null) return null;
      final oldPage = data.logs;
      final logs = oldPage.logs
          .map((log) => log.id == updatedLog.id ? updatedLog : log)
          .toList(growable: false);
      return (
        boxes: data.boxes,
        assignments: data.assignments,
        schedules: data.schedules,
        device: data.device,
        logs: DoseLogPage(
          logs: logs,
          page: oldPage.page,
          perPage: oldPage.perPage,
          total: oldPage.total,
          totalPages: oldPage.totalPages,
        ),
        lastUpdated: data.lastUpdated,
      );
    }

    setState(() {
      _dashboardData = replace(_dashboardData);
      _lastDashboard = replace(_lastDashboard);
    });
  }

  void _cancelDoseReminder(DoseLog log) {
    final scheduleId = log.scheduleId;
    if (scheduleId == null) return;
    unawaited(() async {
      try {
        await NotificationService.instance.cancelOverdueReminder(
          scheduleId: scheduleId,
          scheduledAt: log.scheduledAt,
        );
      } catch (_) {
        // The next reminder sync also skips confirmed doses.
      }
    }());
  }

  void _refreshPhysicalStatusAfterConfirm(int boxNumber) {
    unawaited(() async {
      for (final delay in const <Duration>[
        Duration(seconds: 6),
        Duration(seconds: 12),
      ]) {
        await Future<void>.delayed(delay);
        if (!mounted) return;
        try {
          final result = await _api.getBoxes();
          if (!mounted) return;
          _replacePhysicalStatus(result.boxes, result.device);
          if (_boxForNumber(result.boxes, boxNumber).lockStatus == 'LOCKED') {
            return;
          }
        } catch (_) {
          // The regular dashboard refresh will try again later.
        }
      }
    }());
  }

  void _replacePhysicalStatus(List<MedicineBox> boxes, DeviceStatus device) {
    _DashboardData? replace(_DashboardData? data) {
      if (data == null) return null;
      return (
        boxes: boxes,
        assignments: data.assignments,
        schedules: data.schedules,
        device: device,
        logs: data.logs,
        lastUpdated: DateTime.now(),
      );
    }

    setState(() {
      _dashboardData = replace(_dashboardData);
      _lastDashboard = replace(_lastDashboard);
    });
  }

  Future<void> _showDoseDetails(DoseLog log) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DoseDetailsSheet(
        log: log,
        boxLabels: _boxLabels,
        onConfirm: log.canConfirm
            ? () {
                Navigator.pop(context);
                if (mounted) _confirmDose(log);
              }
            : null,
      ),
    );
  }

  void _onMedicineDataChanged() {
    setState(() {
      _scheduleRevision++;
      _future = _load();
    });
  }

  Future<void> _onBoxLabelsChanged(Map<int, String> labels) async {
    setState(() {
      _boxLabels = Map<int, String>.unmodifiable(labels);
      _medicineRevision++;
      _scheduleRevision++;
      _future = _load();
    });
  }

  void _onDisplayNameChanged(String name) {
    setState(() => _displayNameOverride = name.trim());
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final rawName =
        _displayNameOverride ?? widget.user.displayName?.trim() ?? '';
    final name = rawName.trim();
    final greetingName = name.isNotEmpty
        ? name.split(RegExp(r'\s+')).first
        : strings.text('friend');
    final dashboard = _lastDashboard;

    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _tabIndex,
          children: [
            _DashboardTab(
              future: _future,
              cachedData: _dashboardData,
              greetingName: greetingName,
              boxLabels: _boxLabels,
              confirmingDoseIds: _confirmingDoseIds,
              onRefresh: _refresh,
              onConfirm: _confirmDose,
              onOpenDetails: _showDoseDetails,
              onAddMedicine: () => setState(() => _tabIndex = 1),
              onOpenSchedule: () => setState(() => _tabIndex = 2),
            ),
            MedicineScreen(
              key: ValueKey<int>(_medicineRevision),
              api: _api,
              onDataChanged: _onMedicineDataChanged,
            ),
            ScheduleScreen(
              key: ValueKey<int>(_scheduleRevision),
              api: _api,
              onDataChanged: _refresh,
            ),
            ProfileScreen(
              userKey: widget.user.uid,
              name: name,
              email: widget.user.email ?? '',
              themeMode: widget.themeMode,
              locale: widget.locale,
              boxLabels: _boxLabels,
              boxes: dashboard?.boxes ?? const <MedicineBox>[],
              assignments: dashboard?.assignments ?? const <Assignment>[],
              doseLogs: dashboard?.logs.logs ?? const <DoseLog>[],
              device: dashboard?.device,
              onThemeModeChanged: widget.onThemeModeChanged,
              onLocaleChanged: widget.onLocaleChanged,
              onDisplayNameChanged: _onDisplayNameChanged,
              onBoxLabelsChanged: _onBoxLabelsChanged,
              onSignOut: widget.onSignOut,
              onRemindersChanged: _refresh,
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: AppTapGuard.protectValue(
          (index) => setState(() => _tabIndex = index),
        ),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: strings.text('home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.medication_outlined),
            selectedIcon: const Icon(Icons.medication_rounded),
            label: strings.text('medicines'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.calendar_month_outlined),
            selectedIcon: const Icon(Icons.calendar_month_rounded),
            label: strings.text('schedule'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline_rounded),
            selectedIcon: const Icon(Icons.person_rounded),
            label: strings.text('profile'),
          ),
        ],
      ),
    );
  }
}

class _DashboardTab extends StatelessWidget {
  const _DashboardTab({
    required this.future,
    required this.cachedData,
    required this.greetingName,
    required this.boxLabels,
    required this.confirmingDoseIds,
    required this.onRefresh,
    required this.onConfirm,
    required this.onOpenDetails,
    required this.onAddMedicine,
    required this.onOpenSchedule,
  });

  final Future<_DashboardData> future;
  final _DashboardData? cachedData;
  final String greetingName;
  final Map<int, String> boxLabels;
  final Set<int> confirmingDoseIds;
  final VoidCallback onRefresh;
  final Future<void> Function(DoseLog log) onConfirm;
  final Future<void> Function(DoseLog log) onOpenDetails;
  final VoidCallback onAddMedicine;
  final VoidCallback onOpenSchedule;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);

    return FutureBuilder<_DashboardData>(
      future: future,
      builder: (context, snapshot) {
        final data = cachedData ?? snapshot.data;
        final logs = data?.logs.logs ?? const <DoseLog>[];
        final upcoming =
            logs
                .where(
                  (log) => log.status == 'pending' || log.status == 'opened',
                )
                .toList()
              ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
        final history = logs.toList()
          ..sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));
        final visibleHistory = history.take(10).toList(growable: false);
        final resolvedBoxLabels = <int, String>{...boxLabels};
        for (var number = 1; number <= 3; number++) {
          resolvedBoxLabels.putIfAbsent(
            number,
            () => '${strings.text('box')} $number',
          );
        }
        final nextDose = _findNextDose(
          logs: logs,
          assignments: data?.assignments ?? const <Assignment>[],
          schedules: data?.schedules ?? const <Schedule>[],
          boxLabels: resolvedBoxLabels,
          now: DateTime.now(),
        );

        return AppStateView(
          isLoading:
              data == null &&
              snapshot.connectionState == ConnectionState.waiting,
          error: data == null && snapshot.hasError ? snapshot.error : null,
          isEmpty: false,
          onRetry: onRefresh,
          child: RefreshIndicator(
            onRefresh: () async {
              onRefresh();
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      Row(
                        children: [
                          const BrandMark(size: 46, compact: true),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${strings.text('hello')}, $greetingName',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  strings.text('homeSubtitle'),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.muted(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: AppTapGuard.protect(onRefresh),
                            icon: Icon(
                              Icons.refresh_rounded,
                              color: AppColors.foreground(context),
                            ),
                            tooltip: strings.text('retry'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              strings.text('smartBoxDashboard'),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            strings.text('autoRefresh'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.muted(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _DeviceBadge(
                        device: data?.device,
                        lastUpdated: data?.lastUpdated,
                      ),
                      const SizedBox(height: 16),
                      _NextDoseCard(
                        dose: nextDose,
                        onConfirm: onConfirm,
                        isConfirming: nextDose?.log != null &&
                            confirmingDoseIds.contains(nextDose!.log!.id),
                      ),
                      const SizedBox(height: 22),
                      _SectionHeader(title: strings.text('boxStatus')),
                      const SizedBox(height: 12),
                      ResponsiveGrid(
                        children: [
                          for (var number = 1; number <= 3; number++)
                            _BoxCard(
                              box: _boxForNumber(data?.boxes, number),
                              assignments:
                                  (data?.assignments ?? const <Assignment>[])
                                      .where(
                                        (assignment) =>
                                            assignment.boxNumber == number &&
                                            assignment.isActive,
                                      )
                                      .toList(growable: false),
                              label:
                                  boxLabels[number] ??
                                  '${strings.text('box')} $number',
                            ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      _SectionHeader(title: strings.text('upcoming')),
                      const SizedBox(height: 12),
                    ]),
                  ),
                ),
                if (upcoming.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverToBoxAdapter(
                      child: _EmptyHint(text: strings.text('noDoses')),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final log = upcoming[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _DoseTile(
                              log: log,
                              boxLabel:
                                  boxLabels[log.boxNumber] ??
                                  '${strings.text('box')} ${log.boxNumber}',
                              onTap: AppTapGuard.protect(
                                () => onOpenDetails(log),
                              )!,
                              onConfirm: log.canConfirm
                                  ? () => onConfirm(log)
                                  : null,
                              isConfirming: confirmingDoseIds.contains(log.id),
                            ),
                          );
                        },
                        childCount: upcoming.length,
                        addAutomaticKeepAlives: false,
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
                  sliver: SliverToBoxAdapter(
                    child: _SectionHeader(title: strings.text('doseHistory')),
                  ),
                ),
                if (visibleHistory.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverToBoxAdapter(
                      child: _EmptyHint(text: strings.text('noDoses')),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final log = visibleHistory[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _DoseTile(
                              log: log,
                              boxLabel:
                                  boxLabels[log.boxNumber] ??
                                  '${strings.text('box')} ${log.boxNumber}',
                              onTap: AppTapGuard.protect(
                                () => onOpenDetails(log),
                              )!,
                            ),
                          );
                        },
                        childCount: visibleHistory.length,
                        addAutomaticKeepAlives: false,
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _SectionHeader(title: strings.text('quickActions')),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _QuickAction(
                                icon: Icons.add_circle_outline_rounded,
                                label: strings.text('addMedicine'),
                                onTap: AppTapGuard.protect(onAddMedicine)!,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _QuickAction(
                                icon: Icons.calendar_month_outlined,
                                label: strings.text('schedule'),
                                onTap: AppTapGuard.protect(onOpenSchedule)!,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DeviceBadge extends StatelessWidget {
  const _DeviceBadge({required this.device, this.lastUpdated});

  final DeviceStatus? device;
  final DateTime? lastUpdated;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final online = device?.isOnline ?? false;
    final color = online ? AppColors.success : AppColors.warning;
    final label = online
        ? strings.text('deviceOnline')
        : strings.text('deviceOffline');

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.router_rounded, size: 20, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.text('status'),
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              StatusPill(label: label, color: color),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              Text(
                '${strings.text('lastSeen')}: ${device?.lastSeenAt == null ? '—' : dateTimeLabel(context, device!.lastSeenAt)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.muted(context),
                ),
              ),
              Text(
                '${strings.text('lastUpdate')}: ${lastUpdated == null ? '—' : dateTimeLabel(context, lastUpdated)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.muted(context),
                ),
              ),
              if (device?.firmwareVersion?.trim().isNotEmpty == true)
                Text(
                  '${strings.text('firmware')}: ${device!.firmwareVersion}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.muted(context),
                  ),
                ),
              if (device?.uptimeSeconds != null)
                Text(
                  '${strings.text('uptime')}: ${_formatUptime(device!.uptimeSeconds!)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.muted(context),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NextDoseCard extends StatelessWidget {
  const _NextDoseCard({
    required this.dose,
    required this.onConfirm,
    required this.isConfirming,
  });

  final _NextDose? dose;
  final Future<void> Function(DoseLog log) onConfirm;
  final bool isConfirming;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final next = dose;
    final confirmableLog = next?.log;
    final medicineName = next?.medicationName.trim() ?? '';
    final details = <String>[];
    if (next != null) {
      if (next.medicationDosage.trim().isNotEmpty) {
        details.add(next.medicationDosage);
      }
      if (next.boxLabel.isNotEmpty) details.add(next.boxLabel);
      details.add(dateTimeLabel(context, next.scheduledAt));
    }
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.teal, AppColors.aqua],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.teal.withValues(alpha: .22),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.white.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  strings.text('nextDose'),
                  style: const TextStyle(
                    color: AppColors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
              const Spacer(),
              const Icon(Icons.medication_rounded, color: AppColors.white),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            medicineName.isNotEmpty
                ? medicineName
                : strings.text('noDoses'),
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            next == null ? strings.text('nextDoseHint') : details.join(' - '),
            style: TextStyle(
              color: AppColors.white.withValues(alpha: .92),
              fontSize: 14,
            ),
          ),
          if (confirmableLog?.canConfirm == true) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: isConfirming
                  ? null
                  : AppTapGuard.protect(() => onConfirm(confirmableLog!)),
              icon: isConfirming
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.white,
                      ),
                    )
                  : const Icon(
                      Icons.check_circle_outline_rounded,
                      color: AppColors.white,
                    ),
              label: Text(
                isConfirming
                    ? strings.text('loading')
                    : strings.text('confirmTaken'),
                style: const TextStyle(color: AppColors.white),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppColors.white.withValues(alpha: .7)),
              ),
            ),
          ] else if (next != null) ...[
            const SizedBox(height: 10),
            Text(
              strings.text('nextDoseHint'),
              style: TextStyle(color: AppColors.white.withValues(alpha: .9)),
            ),
          ],
        ],
      ),
    );
  }
}

class _BoxCard extends StatelessWidget {
  const _BoxCard({
    required this.box,
    required this.assignments,
    required this.label,
  });

  final MedicineBox box;
  final List<Assignment> assignments;
  final String label;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final medicationNames = assignments
        .map((assignment) => assignment.medicationName)
        .where((name) => name.trim().isNotEmpty)
        .toSet()
        .join(', ');
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.teal.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Center(
                  child: Text(
                    '${box.boxNumber}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: AppColors.teal,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      medicationNames.isEmpty
                          ? strings.text('noAssignments')
                          : medicationNames,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
              StatusPill(
                label: _boxStatusLabel(strings, box.status),
                color: _boxStatusColor(box.status),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: AppColors.border(context)),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 16,
                color: AppColors.muted(context),
              ),
              const SizedBox(width: 6),
              Text(
                lockLabel(strings, box.lockStatus),
                style: theme.textTheme.bodySmall,
              ),
              const Spacer(),
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: _ledColor(context, box.ledStatus),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _SensorStatusRow(
            label: strings.text('handSensor'),
            value: box.handSensorStatus ?? box.sensorStatus,
          ),
          const SizedBox(height: 8),
          _SensorStatusRow(
            label: strings.text('distanceSensor'),
            value: box.distanceSensorStatus ?? box.sensorStatus,
          ),
        ],
      ),
    );
  }
}

class _SensorStatusRow extends StatelessWidget {
  const _SensorStatusRow({required this.label, required this.value});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final normalized = value?.trim().toLowerCase();
    final available =
        normalized != null &&
        normalized.isNotEmpty &&
        normalized != 'unavailable' &&
        normalized != 'offline';
    final color = available ? AppColors.success : AppColors.muted(context);

    return Row(
      children: [
        Icon(Icons.sensors_rounded, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        StatusPill(
          label: available
              ? strings.text('sensorAvailable')
              : strings.text('sensorUnavailable'),
          color: color,
        ),
      ],
    );
  }
}

class _DoseTile extends StatelessWidget {
  const _DoseTile({
    required this.log,
    required this.boxLabel,
    required this.onTap,
    this.onConfirm,
    this.isConfirming = false,
  });

  final DoseLog log;
  final String boxLabel;
  final VoidCallback onTap;
  final VoidCallback? onConfirm;
  final bool isConfirming;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final color = _statusColor(log.status);

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: InkWell(
        onTap: AppTapGuard.protect(onTap),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 360;
              final trailingWidth = narrow ? 88.0 : 112.0;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.medication_rounded, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          log.medicationName.isEmpty
                              ? strings.text('medicineName')
                              : log.medicationName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${log.medicationDosage} • $boxLabel • '
                          '${dateTimeLabel(context, log.scheduledAt)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.muted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: trailingWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: StatusPill(
                            label: statusLabel(strings, log.status),
                            color: color,
                          ),
                        ),
                        if (onConfirm != null || isConfirming)
                          isConfirming
                              ? const Padding(
                                  padding: EdgeInsets.all(10),
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : TextButton(
                                  onPressed: AppTapGuard.protect(onConfirm),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      strings.text('confirmTaken'),
                                    ),
                                  ),
                                ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DoseDetailsSheet extends StatelessWidget {
  const _DoseDetailsSheet({
    required this.log,
    required this.boxLabels,
    required this.onConfirm,
  });

  final DoseLog log;
  final Map<int, String> boxLabels;
  final VoidCallback? onConfirm;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final color = _statusColor(log.status);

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
              Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.text('doseDetails'),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  StatusPill(
                    label: statusLabel(strings, log.status),
                    color: color,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              AppCard(
                child: Column(
                  children: [
                    _DetailRow(
                      label: strings.text('medicineName'),
                      value: log.medicationName,
                    ),
                    _DetailRow(
                      label: strings.text('dosage'),
                      value: log.medicationDosage,
                    ),
                    _DetailRow(
                      label: strings.text('box'),
                      value:
                          boxLabels[log.boxNumber] ??
                          '${strings.text('box')} ${log.boxNumber}',
                    ),
                    _DetailRow(
                      label: strings.text('scheduledAt'),
                      value: dateTimeLabel(context, log.scheduledAt),
                    ),
                    _DetailRow(
                      label: strings.text('openedAt'),
                      value: dateTimeLabel(context, log.openedAt),
                    ),
                    _DetailRow(
                      label: strings.text('confirmedAt'),
                      value: dateTimeLabel(context, log.confirmedAt),
                    ),
                    if (log.notes != null && log.notes!.trim().isNotEmpty)
                      _DetailRow(
                        label: strings.text('notes'),
                        value: log.notes!,
                      ),
                  ],
                ),
              ),
              if (onConfirm != null) ...[
                const SizedBox(height: 12),
                Text(
                  strings.text('confirmTakenHint'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.muted(context),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: AppTapGuard.protect(onConfirm),
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  label: Text(strings.text('confirmTaken')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.muted(context)),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: AppColors.muted(context)),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface(context),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: AppTapGuard.protect(onTap),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border(context)),
          ),
          child: Row(
            children: [
              Icon(icon, color: AppColors.teal),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Color _statusColor(String status) => switch (status) {
  'confirmed' => AppColors.success,
  'taken' => AppColors.success,
  'late' => AppColors.warning,
  'opened' => AppColors.teal,
  'missed' => AppColors.error,
  'unconfirmed' => AppColors.error,
  'failed' => AppColors.error,
  _ => AppColors.warning,
};

Color _boxStatusColor(String status) => switch (status) {
  'open' || 'due' => AppColors.warning,
  'error' => AppColors.error,
  _ => AppColors.success,
};

String _boxStatusLabel(AppStrings strings, String status) => switch (status) {
  'idle' => strings.text('boxIdle'),
  'due' => strings.text('boxDue'),
  'open' => strings.text('boxOpen'),
  'error' => strings.text('boxError'),
  _ => status,
};

Color _ledColor(BuildContext context, String led) => switch (led) {
  'GREEN' => AppColors.success,
  'RED' => AppColors.error,
  'YELLOW' => AppColors.warning,
  'BLUE' => AppColors.teal,
  _ => AppColors.muted(context),
};

String _formatUptime(int seconds) {
  final duration = Duration(seconds: seconds);
  final days = duration.inDays;
  final hours = duration.inHours.remainder(24);
  final minutes = duration.inMinutes.remainder(60);
  if (days > 0) return '${days}d ${hours}h';
  if (duration.inHours > 0) return '${duration.inHours}h ${minutes}m';
  return '${duration.inMinutes}m';
}

MedicineBox _boxForNumber(List<MedicineBox>? boxes, int number) {
  for (final box in boxes ?? const <MedicineBox>[]) {
    if (box.boxNumber == number) return box;
  }
  return MedicineBox(
    id: 0,
    boxNumber: number,
    status: 'idle',
    ledStatus: 'OFF',
    lockStatus: 'LOCKED',
  );
}
