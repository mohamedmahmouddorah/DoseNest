import 'package:flutter/material.dart';

import '../api/api_exception.dart';
import '../api/api_models.dart';
import '../api/dose_nest_api.dart';
import '../localization/app_strings.dart';
import '../theme/app_colors.dart';
import '../utils/box_preferences.dart';
import '../utils/formatters.dart';
import '../utils/schedule_planner.dart';
import '../utils/app_tap_guard.dart';
import '../widgets/app_ui.dart';
import '../widgets/auth_widgets.dart';

/// Design part 3 — Add / Edit Medicine.
///
/// Medication catalog, box assignment and enable/pause are stored in the
/// Dose Nest REST API; Firebase is used for sign-in only.
class MedicineScreen extends StatefulWidget {
  const MedicineScreen({this.api, this.onDataChanged, super.key});

  final DoseNestApi? api;
  final VoidCallback? onDataChanged;

  @override
  State<MedicineScreen> createState() => _MedicineScreenState();
}

typedef _MedicineData = ({
  List<Medication> medications,
  List<Assignment> assignments,
});

typedef _MedicineSaveResult = ({
  Medication medication,
  Assignment? assignment,
  String? warning,
});

class _MedicineScheduleDraft {
  _MedicineScheduleDraft({this.id, required this.time});

  final int? id;
  String time;
}

Assignment _withDisplayDetails(
  Assignment assignment, {
  Assignment? previous,
  Medication? medication,
}) {
  final boxNumber = assignment.boxNumber > 0
      ? assignment.boxNumber
      : (previous?.boxNumber ?? 0) > 0
      ? previous!.boxNumber
      : assignment.boxId;
  return Assignment(
    id: assignment.id,
    medicationId: assignment.medicationId,
    boxId: assignment.boxId,
    quantity: assignment.quantity,
    startDate: assignment.startDate,
    endDate: assignment.endDate,
    isActive: assignment.isActive,
    medicationName: assignment.medicationName.isNotEmpty
        ? assignment.medicationName
        : (previous?.medicationName.isNotEmpty == true
              ? previous!.medicationName
              : medication?.name ?? ''),
    medicationDosage: assignment.medicationDosage.isNotEmpty
        ? assignment.medicationDosage
        : (previous?.medicationDosage.isNotEmpty == true
              ? previous!.medicationDosage
              : medication?.dosage ?? ''),
    boxNumber: boxNumber,
  );
}

class _MedicineScreenState extends State<MedicineScreen> {
  DoseNestApi get _api => widget.api ?? DoseNestApi.instance;

  _MedicineData? _loadedData;
  Object? _loadError;
  bool _isLoading = true;
  final Set<int> _updatingAssignmentIds = <int>{};
  Map<int, String> _boxLabels = const <int, String>{};

  @override
  void initState() {
    super.initState();
    _loadIntoState();
    BoxPreferences.loadLabels().then((labels) {
      if (mounted) setState(() => _boxLabels = labels);
    });
  }

  Future<_MedicineData> _load() async {
    final results = await Future.wait<Object>(<Future<Object>>[
      _api.getMedications(),
      _api.getAssignments(),
    ]);
    final data = (
      medications: results[0] as List<Medication>,
      assignments: results[1] as List<Assignment>,
    );
    return data;
  }

  Future<void> _loadIntoState() async {
    try {
      final data = await _load();
      if (!mounted) return;
      setState(() {
        _loadedData = data;
        _loadError = null;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error;
        _isLoading = false;
      });
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    await _loadIntoState();
  }

  static Assignment? _assignmentFor(int medicationId, List<Assignment> list) {
    for (final a in list.reversed) {
      if (a.medicationId == medicationId && a.isActive) return a;
    }
    for (final a in list.reversed) {
      if (a.medicationId == medicationId) return a;
    }
    return null;
  }

  void _setData(_MedicineData data) {
    _loadedData = data;
    setState(() {
      _loadError = null;
      _isLoading = false;
    });
    widget.onDataChanged?.call();
  }

  void _replaceAssignment(Assignment updated, {Assignment? previous}) {
    final current = _loadedData;
    if (current == null) {
      _refresh();
      return;
    }
    final oldAssignment =
        current.assignments
            .where((item) => item.id == updated.id)
            .firstOrNull ??
        previous;
    final medication = current.medications
        .where((item) => item.id == updated.medicationId)
        .firstOrNull;
    final displayAssignment = _withDisplayDetails(
      updated,
      previous: oldAssignment,
      medication: medication,
    );
    final assignments =
        current.assignments.where((item) => item.id != updated.id).toList()
          ..add(displayAssignment);
    _setData((medications: current.medications, assignments: assignments));
  }

  Future<void> _openEditor(Medication? medicine, Assignment? assignment) async {
    if (_loadedData == null) {
      await _loadIntoState();
    }
    if (!mounted) return;

    final saved = await showModalBottomSheet<_MedicineSaveResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _MedicineForm(
        api: _api,
        medicine: medicine,
        assignment: assignment,
      ),
    );
    if (saved == null || !mounted) return;

    // Render the API's saved response immediately instead of waiting for a
    // second GET request before the medicine appears in this tab.
    final current =
        _loadedData ??
        (medications: <Medication>[], assignments: <Assignment>[]);

    final medications =
        current.medications
            .where((item) => item.id != saved.medication.id)
            .toList()
          ..add(saved.medication);
    final assignments = current.assignments
        .where(
          (item) => saved.assignment == null || item.id != saved.assignment!.id,
        )
        .toList();
    if (saved.assignment != null) {
      assignments.add(
        _withDisplayDetails(
          saved.assignment!,
          previous: assignment,
          medication: saved.medication,
        ),
      );
    }
    final updatedData = (medications: medications, assignments: assignments);
    _setData(updatedData);
    showAppMessage(
      context,
      saved.warning ?? AppStrings.of(context).text('saved'),
    );
  }

  Future<void> _toggleAssignment(Assignment assignment) async {
    if (!_updatingAssignmentIds.add(assignment.id)) return;
    final proposed = assignment.copyWith(isActive: !assignment.isActive);
    try {
      await _api.updateAssignment(assignment.id, proposed);
      if (mounted) _replaceAssignment(proposed, previous: assignment);
    } catch (error) {
      if (!mounted) return;
      showApiError(context, error);
    } finally {
      _updatingAssignmentIds.remove(assignment.id);
    }
  }

  Future<void> _delete(Medication medicine) async {
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(strings.text('confirmDeleteMedicine')),
        content: Text(medicine.name),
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
      await _api.deleteMedicationCascade(medicine.id);
      if (!mounted) return;
      final current = _loadedData;
      if (current != null) {
        _setData((
          medications: current.medications
              .where((item) => item.id != medicine.id)
              .toList(),
          assignments: current.assignments
              .where((item) => item.medicationId != medicine.id)
              .toList(),
        ));
      } else {
        _refresh();
      }
      showAppMessage(context, strings.text('deleted'));
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppMessage(
        context,
        error.isConflict
            ? strings.text('deleteBlockedByHistory')
            : (error.firstFieldError ?? error.message),
      );
    } catch (error) {
      if (mounted) showApiError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final data = _loadedData;
    final medications = data?.medications ?? const <Medication>[];
    final assignments = data?.assignments ?? const <Assignment>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.text('medicines'),
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      strings.text('scheduleHint'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: AppTapGuard.protect(() => _openEditor(null, null)),
                icon: const Icon(Icons.add_rounded),
                label: Text(strings.text('addMedicine')),
              ),
            ],
          ),
        ),
        Expanded(
          child: AppStateView(
            isLoading: _isLoading,
            error: _loadError,
            isEmpty: data != null && medications.isEmpty,
            emptyText: strings.text('noMedicines'),
            onRetry: _refresh,
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  ResponsiveGrid(
                    children: [
                      for (final medicine in medications)
                        _MedicineCard(
                          medicine: medicine,
                          assignment: _assignmentFor(medicine.id, assignments),
                          boxLabels: _boxLabels,
                          onEdit: () => _openEditor(
                            medicine,
                            _assignmentFor(medicine.id, assignments),
                          ),
                          onDelete: () => _delete(medicine),
                          onToggle: _toggleAssignment,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MedicineCard extends StatelessWidget {
  const _MedicineCard({
    required this.medicine,
    required this.assignment,
    required this.boxLabels,
    required this.onEdit,
    required this.onDelete,
    required this.onToggle,
  });

  final Medication medicine;
  final Assignment? assignment;
  final Map<int, String> boxLabels;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final void Function(Assignment assignment) onToggle;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.teal.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.medication_rounded,
                  color: AppColors.teal,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      medicine.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      medicine.dosage,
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
                tooltip: strings.text('edit'),
                color: AppColors.teal,
              ),
              IconButton(
                onPressed: AppTapGuard.protect(onDelete),
                icon: const Icon(Icons.delete_outline_rounded),
                tooltip: strings.text('delete'),
                color: AppColors.error,
              ),
            ],
          ),
          if (medicine.description != null &&
              medicine.description!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              medicine.description!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted(context),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Divider(height: 1, color: AppColors.border(context)),
          const SizedBox(height: 12),
          if (assignment == null)
            Text(
              strings.text('noAssignments'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted(context),
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      size: 17,
                      color: AppColors.teal,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${boxLabels[assignment!.boxNumber] ?? '${strings.text('box')} ${assignment!.boxNumber}'} · ${assignment!.quantity}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${assignment!.startDate} → ${assignment!.endDate ?? '—'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.muted(context),
                  ),
                ),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: assignment!.isActive,
                  onChanged: AppTapGuard.protectValue(
                    (_) => onToggle(assignment!),
                  ),
                  title: Text(
                    strings.text('enabled'),
                    style: theme.textTheme.bodyMedium,
                  ),
                  activeThumbColor: AppColors.teal,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MedicineForm extends StatefulWidget {
  const _MedicineForm({
    required this.api,
    this.medicine,
    this.assignment,
  });

  final DoseNestApi api;
  final Medication? medicine;
  final Assignment? assignment;

  @override
  State<_MedicineForm> createState() => _MedicineFormState();
}

class _MedicineFormState extends State<_MedicineForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _dosage;
  late final TextEditingController _description;
  late final TextEditingController _quantity;
  late int _boxId;
  late DateTime _startDate;
  DateTime? _endDate;
  late bool _isActive;
  bool _busy = false;
  bool _scheduleLoading = false;
  Object? _scheduleLoadError;

  Map<int, String> _boxLabels = const <int, String>{};
  ScheduleMode _scheduleMode = ScheduleMode.fixed;
  final List<Schedule> _existingSchedules = <Schedule>[];
  final List<_MedicineScheduleDraft> _scheduleDrafts =
      <_MedicineScheduleDraft>[];
  String? _firstTime;
  bool _scheduleTimeError = false;
  int _intervalHours = 8;
  static const List<int> _allDays = [1, 2, 3, 4, 5, 6, 7];
  final Set<int> _days = {..._allDays};

  @override
  void initState() {
    super.initState();
    final med = widget.medicine;
    final assignment = widget.assignment;
    _name = TextEditingController(text: med?.name ?? '');
    _dosage = TextEditingController(text: med?.dosage ?? '');
    _description = TextEditingController(text: med?.description ?? '');
    _quantity = TextEditingController(text: '${assignment?.quantity ?? 30}');
    _boxId = assignment?.boxId ?? 1;
    _startDate =
        DateTime.tryParse(assignment?.startDate ?? '') ??
        DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    _endDate = assignment?.endDate == null
        ? null
        : DateTime.tryParse(assignment!.endDate!);
    _isActive = assignment?.isActive ?? true;
    if (assignment != null) {
      _scheduleLoading = true;
      _loadExistingSchedules();
    }
    BoxPreferences.loadLabels().then((labels) {
      if (mounted) setState(() => _boxLabels = labels);
    });
  }

  Future<void> _loadExistingSchedules() async {
    final assignmentId = widget.assignment?.id;
    if (assignmentId == null) return;
    setState(() {
      _scheduleLoading = true;
      _scheduleLoadError = null;
    });
    try {
      final schedules = await widget.api.getSchedules(
        assignmentId: assignmentId,
      );
      if (!mounted) return;
      setState(() {
        _existingSchedules
          ..clear()
          ..addAll(schedules);
        _scheduleDrafts
          ..clear()
          ..addAll(
            schedules.map(
              (schedule) => _MedicineScheduleDraft(
                id: schedule.id,
                time: schedule.scheduledTime,
              ),
            ),
          );
        if (schedules.isNotEmpty) {
          _firstTime = schedules.first.scheduledTime;
          _days
            ..clear()
            ..addAll(schedules.first.daysOfWeek);
        }
        _scheduleLoading = false;
        _scheduleLoadError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _scheduleLoading = false;
        _scheduleLoadError = error;
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _dosage.dispose();
    _description.dispose();
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool start}) async {
    final strings = AppStrings.of(context);
    final initial = start ? _startDate : (_endDate ?? _startDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 5),
      locale: Localizations.localeOf(context),
      helpText: strings.text(start ? 'startDate' : 'endDate'),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        _startDate = picked;
        if (_endDate != null && _endDate!.isBefore(picked)) _endDate = null;
      } else {
        _endDate = picked;
      }
    });
  }

  TimeOfDay _timeOfDay(String value) {
    final parts = value.split(':');
    return TimeOfDay(
      hour: int.tryParse(parts.firstOrNull ?? '') ?? 8,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
    );
  }

  Future<void> _pickTime({
    required bool firstDose,
    _MedicineScheduleDraft? schedule,
  }) async {
    final initial = _timeOfDay(
      firstDose
          ? (_firstTime ?? '08:00')
          : (schedule?.time ?? _scheduleDrafts.lastOrNull?.time ?? '08:00'),
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    final formatted = formatTime(picked);
    if (!firstDose &&
        _scheduleDrafts.any(
          (item) => item != schedule && item.time == formatted,
        )) {
      showAppMessage(context, AppStrings.of(context).text('duplicateDoseTime'));
      return;
    }
    setState(() {
      if (firstDose) {
        _firstTime = formatted;
        _scheduleTimeError = false;
        return;
      }
      if (schedule == null) {
        _scheduleDrafts.add(_MedicineScheduleDraft(time: formatted));
      } else {
        schedule.time = formatted;
      }
      _scheduleTimeError = false;
    });
  }

  List<_MedicineScheduleDraft> _scheduleDraftsForSave() {
    if (_scheduleMode == ScheduleMode.fixed) {
      return _scheduleDrafts
          .map((item) => _MedicineScheduleDraft(id: item.id, time: item.time))
          .toList();
    }
    if (_firstTime == null) return const <_MedicineScheduleDraft>[];
    final times = expandInterval(_firstTime!, _intervalHours);
    return List<_MedicineScheduleDraft>.generate(
      times.length,
      (index) => _MedicineScheduleDraft(
        id: index < _scheduleDrafts.length ? _scheduleDrafts[index].id : null,
        time: times[index],
      ),
    );
  }

  Future<void> _saveSchedules(
    int assignmentId,
    List<_MedicineScheduleDraft> drafts,
  ) async {
    final days = _days.toList()..sort();
    final retainedIds = <int>{};
    for (final draft in drafts) {
      final schedule = Schedule(
        id: draft.id ?? 0,
        assignmentId: assignmentId,
        scheduledTime: draft.time,
        daysOfWeek: days,
        isActive: _isActive,
      );
      if (draft.id == null) {
        final created = await widget.api.createSchedule(schedule);
        retainedIds.add(created.id);
      } else {
        await widget.api.updateSchedule(draft.id!, schedule);
        retainedIds.add(draft.id!);
      }
    }
    for (final schedule in _existingSchedules) {
      if (!retainedIds.contains(schedule.id)) {
        await widget.api.deleteSchedule(schedule.id);
      }
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!_formKey.currentState!.validate()) return;
    final strings = AppStrings.of(context);
    if (_scheduleLoading || _scheduleLoadError != null) return;
    final schedulesToSave = _scheduleDraftsForSave();
    if (schedulesToSave.isEmpty) {
      setState(() => _scheduleTimeError = true);
      showAppMessage(context, strings.text('doseTimeRequired'));
      return;
    }
    if (_days.isEmpty) {
      showAppMessage(context, strings.text('daysRequired'));
      return;
    }

    final assignmentDraft = Assignment(
      id: widget.assignment?.id ?? 0,
      medicationId: widget.medicine?.id ?? 0,
      boxId: _boxId,
      quantity: int.tryParse(_quantity.text) ?? 0,
      startDate: ymd(_startDate),
      endDate: _endDate == null ? null : ymd(_endDate!),
      isActive: _isActive,
    );
    setState(() => _busy = true);
    try {
      final medicine = Medication(
        id: widget.medicine?.id ?? 0,
        name: _name.text.trim(),
        dosage: _dosage.text.trim(),
        description: _description.text.trim().isEmpty
            ? null
            : _description.text.trim(),
      );
      final savedMedicine = widget.medicine == null
          ? await widget.api.createMedication(medicine)
          : await widget.api.updateMedication(widget.medicine!.id, medicine);

      Assignment? savedAssignment = widget.assignment;
      String? warning;
      final assignment = assignmentDraft.copyWith(
        medicationId: savedMedicine.id,
      );
      try {
        savedAssignment = widget.assignment == null
            ? await widget.api.createAssignment(assignment)
            : await widget.api.updateAssignment(
                widget.assignment!.id,
                assignment,
              );

        await _saveSchedules(savedAssignment.id, schedulesToSave);
      } catch (error) {
        warning = '${strings.text('medicineSavedPartial')} '
            '${apiErrorMessage(error, strings)}';
      }

      if (!mounted) return;
      final displayAssignment = savedAssignment == null
          ? null
          : _withDisplayDetails(
              savedAssignment,
              previous: widget.assignment,
              medication: savedMedicine,
            );
      Navigator.pop(context, (
        medication: savedMedicine,
        assignment: displayAssignment,
        warning: warning,
      ));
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
                  widget.medicine == null
                      ? strings.text('addMedicineTitle')
                      : strings.text('editMedicine'),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _name,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: strings.text('medicineName'),
                    prefixIcon: const Icon(Icons.medication_rounded),
                  ),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? strings.text('nameRequiredMed')
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _dosage,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: strings.text('dosage'),
                    prefixIcon: const Icon(Icons.local_pharmacy_outlined),
                  ),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? strings.text('dosageRequired')
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _description,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText:
                        '${strings.text('description')} (${strings.text('optional')})',
                    prefixIcon: const Icon(Icons.notes_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow = constraints.maxWidth < 420;
                    final boxField = DropdownButtonFormField<int>(
                      initialValue: _boxId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: strings.text('box'),
                        prefixIcon: const Icon(Icons.inventory_2_outlined),
                      ),
                      items: [
                        for (final box in [1, 2, 3])
                          DropdownMenuItem<int>(
                            value: box,
                            child: Text(
                              _boxLabels[box] ?? '${strings.text('box')} $box',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() => _boxId = value ?? 1),
                    );
                    final quantityField = TextFormField(
                      controller: _quantity,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: strings.text('quantity'),
                        prefixIcon: const Icon(Icons.numbers_rounded),
                      ),
                      validator: (value) {
                        final raw = (value ?? '').trim();
                        final n = int.tryParse(raw);
                        if (raw.isEmpty || n == null || n <= 0) {
                          return strings.text('quantityRequired');
                        }
                        return null;
                      },
                    );
                    if (narrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          boxField,
                          const SizedBox(height: 12),
                          quantityField,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: boxField),
                        const SizedBox(width: 12),
                        Expanded(child: quantityField),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow = constraints.maxWidth < 420;
                    final startButton = OutlinedButton.icon(
                      onPressed: AppTapGuard.protect(
                        () => _pickDate(start: true),
                      ),
                      icon: const Icon(Icons.event_available_outlined),
                      label: Text(
                        '${strings.text(_scheduleMode == ScheduleMode.interval ? 'firstDoseDate' : 'startDate')}: ${ymd(_startDate)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                    final endButton = OutlinedButton.icon(
                      onPressed: AppTapGuard.protect(
                        () => _pickDate(start: false),
                      ),
                      icon: const Icon(Icons.event_busy_outlined),
                      label: Text(
                        '${strings.text('endDate')}: ${_endDate == null ? '—' : ymd(_endDate!)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                    if (narrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          startButton,
                          const SizedBox(height: 12),
                          endButton,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: startButton),
                        const SizedBox(width: 12),
                        Expanded(child: endButton),
                      ],
                    );
                  },
                ),
                if (_scheduleLoading) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 12),
                ] else if (_scheduleLoadError != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    '${strings.text('scheduleLoadFailed')} '
                    '${apiErrorMessage(_scheduleLoadError!, strings)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: AppTapGuard.protect(_loadExistingSchedules),
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(strings.text('retry')),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 16),
                  Text(
                    strings.text('scheduleMode'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text(strings.text('fixedTimes')),
                        avatar: const Icon(Icons.schedule_rounded, size: 17),
                        selected: _scheduleMode == ScheduleMode.fixed,
                        onSelected: AppTapGuard.protectValue(
                          (_) => setState(
                            () => _scheduleMode = ScheduleMode.fixed,
                          ),
                        ),
                      ),
                      ChoiceChip(
                        label: Text(strings.text('everyHours')),
                        avatar: const Icon(Icons.repeat_rounded, size: 17),
                        selected: _scheduleMode == ScheduleMode.interval,
                        onSelected: AppTapGuard.protectValue(
                          (_) => setState(
                            () => _scheduleMode = ScheduleMode.interval,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_scheduleMode == ScheduleMode.fixed) ...[
                    Text(
                      strings.text('doseTimes'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.muted(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final schedule in _scheduleDrafts)
                          InputChip(
                            label: Text(schedule.time),
                            visualDensity: VisualDensity.compact,
                            onPressed: AppTapGuard.protect(
                              () => _pickTime(
                                firstDose: false,
                                schedule: schedule,
                              ),
                            ),
                            onDeleted: AppTapGuard.protect(
                              () => setState(
                                () => _scheduleDrafts.remove(schedule),
                              ),
                            ),
                          ),
                        ActionChip(
                          label: Text(strings.text('addTime')),
                          avatar: const Icon(Icons.add_rounded, size: 17),
                          onPressed: AppTapGuard.protect(
                            () => _pickTime(firstDose: false),
                          ),
                        ),
                      ],
                    ),
                    if (_scheduleTimeError && _scheduleDrafts.isEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        strings.text('doseTimeRequired'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      strings.text('fixedTimesHint'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.muted(context),
                      ),
                    ),
                  ] else ...[
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final narrow = constraints.maxWidth < 420;
                        final hoursField = DropdownButtonFormField<int>(
                          initialValue: _intervalHours,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: strings.text('intervalHours'),
                            prefixIcon: const Icon(Icons.repeat_rounded),
                          ),
                          items: [
                            for (final hours in [1, 2, 3, 4, 6, 8, 12])
                              DropdownMenuItem<int>(
                                value: hours,
                                child: Text('$hours'),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _intervalHours = value ?? 8),
                        );
                        final firstTimeButton = OutlinedButton.icon(
                          onPressed: AppTapGuard.protect(
                            () => _pickTime(firstDose: true),
                          ),
                          icon: const Icon(Icons.access_time_rounded),
                          label: Text(
                            '${strings.text('firstDoseTime')}: ${_firstTime ?? '—'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                        if (narrow) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              hoursField,
                              const SizedBox(height: 12),
                              firstTimeButton,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: hoursField),
                            const SizedBox(width: 12),
                            Expanded(child: firstTimeButton),
                          ],
                        );
                      },
                    ),
                    if (_scheduleTimeError && _firstTime == null) ...[
                      const SizedBox(height: 8),
                      Text(
                        strings.text('doseTimeRequired'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      strings.text('intervalHint'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.muted(context),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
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
                ],
                const SizedBox(height: 10),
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
                          _busy ? null : () => Navigator.pop(context, null),
                        ),
                        child: Text(strings.text('cancel')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: AppTapGuard.protect(
                          _busy ||
                                  _scheduleLoading ||
                                  _scheduleLoadError != null
                              ? null
                              : _save,
                        ),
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
