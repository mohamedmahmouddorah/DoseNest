// Immutable response models for the Dose Nest REST API.
// Parsing is defensive so a null/legacy field never crashes the UI.

int _asInt(Object? value) =>
    value is int ? value : int.tryParse(value?.toString() ?? '') ?? 0;

bool _asBool(Object? value) =>
    value is bool ? value : value.toString() == '1' || value.toString() == 'true';

List<int> _asIntList(Object? value) {
  if (value is List) {
    return value.map(_asInt).where((n) => n >= 1 && n <= 7).toList(growable: false);
  }
  if (value is String) {
    return value
        .split(',')
        .map((e) => int.tryParse(e.trim()) ?? 0)
        .where((n) => n >= 1 && n <= 7)
        .toList(growable: false);
  }
  return const <int>[];
}

DateTime? _asDate(Object? value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString())?.toLocal();
}

class Medication {
  const Medication({
    required this.id,
    required this.name,
    required this.dosage,
    this.description,
  });

  final int id;
  final String name;
  final String dosage;
  final String? description;

  factory Medication.fromJson(Map<String, dynamic> json) => Medication(
        id: _asInt(json['id']),
        name: (json['name'] as String?)?.trim() ?? '',
        dosage: (json['dosage'] as String?)?.trim() ?? '',
        description: json['description'] as String?,
      );

  Map<String, dynamic> toPayload() => <String, dynamic>{
        'name': name,
        'dosage': dosage,
        'description': description,
      };
}

class Assignment {
  const Assignment({
    required this.id,
    required this.medicationId,
    required this.boxId,
    required this.quantity,
    required this.startDate,
    this.endDate,
    required this.isActive,
    this.medicationName = '',
    this.medicationDosage = '',
    this.boxNumber = 0,
  });

  final int id;
  final int medicationId;
  final int boxId;
  final int quantity;
  final String startDate;
  final String? endDate;
  final bool isActive;
  final String medicationName;
  final String medicationDosage;
  final int boxNumber;

  factory Assignment.fromJson(Map<String, dynamic> json) => Assignment(
        id: _asInt(json['id']),
        medicationId: _asInt(json['medication_id']),
        boxId: _asInt(json['box_id']),
        quantity: _asInt(json['quantity']),
        startDate: (json['start_date'] as String?) ?? '',
        endDate: json['end_date'] as String?,
        isActive: _asBool(json['is_active']),
        medicationName: (json['medication_name'] as String?) ?? '',
        medicationDosage: (json['medication_dosage'] as String?) ?? '',
        boxNumber: _asInt(json['box_number']),
      );

  Assignment copyWith({
    int? id,
    int? medicationId,
    int? boxId,
    int? quantity,
    String? startDate,
    String? endDate,
    bool? setEndDate,
    bool? isActive,
  }) => Assignment(
        id: id ?? this.id,
        medicationId: medicationId ?? this.medicationId,
        boxId: boxId ?? this.boxId,
        quantity: quantity ?? this.quantity,
        startDate: startDate ?? this.startDate,
        endDate: setEndDate == true ? endDate : this.endDate,
        isActive: isActive ?? this.isActive,
        medicationName: medicationName,
        medicationDosage: medicationDosage,
        boxNumber: boxNumber,
      );

  Map<String, dynamic> toPayload() => <String, dynamic>{
        'medication_id': medicationId,
        'box_id': boxId,
        'quantity': quantity,
        'start_date': startDate,
        'end_date': endDate,
        'is_active': isActive,
      };
}

class Schedule {
  const Schedule({
    required this.id,
    required this.assignmentId,
    required this.scheduledTime,
    required this.daysOfWeek,
    required this.isActive,
    this.boxNumber = 0,
    this.medicationName = '',
    this.medicationDosage = '',
  });

  final int id;
  final int assignmentId;
  final String scheduledTime;
  final List<int> daysOfWeek;
  final bool isActive;
  final int boxNumber;
  final String medicationName;
  final String medicationDosage;

  factory Schedule.fromJson(Map<String, dynamic> json) {
    final rawTime = (json['scheduled_time'] as String?) ?? '';
    return Schedule(
        id: _asInt(json['id']),
        assignmentId: _asInt(json['assignment_id']),
        scheduledTime: rawTime.length >= 5 ? rawTime.substring(0, 5) : rawTime,
        daysOfWeek: _asIntList(json['days_of_week']),
        isActive: _asBool(json['is_active']),
        boxNumber: _asInt(json['box_number']),
        medicationName: (json['medication_name'] as String?) ?? '',
        medicationDosage: (json['medication_dosage'] as String?) ?? '',
      );
  }

  Schedule copyWith({
    int? id,
    int? assignmentId,
    String? scheduledTime,
    List<int>? daysOfWeek,
    bool? isActive,
  }) => Schedule(
        id: id ?? this.id,
        assignmentId: assignmentId ?? this.assignmentId,
        scheduledTime: scheduledTime ?? this.scheduledTime,
        daysOfWeek: daysOfWeek ?? this.daysOfWeek,
        isActive: isActive ?? this.isActive,
        boxNumber: boxNumber,
        medicationName: medicationName,
        medicationDosage: medicationDosage,
      );

  Map<String, dynamic> toPayload() => <String, dynamic>{
        'assignment_id': assignmentId,
        'scheduled_time': scheduledTime,
        'days_of_week': daysOfWeek,
        'is_active': isActive,
      };
}

class ActiveAssignment {
  const ActiveAssignment({
    required this.id,
    required this.medicationId,
    required this.medicationName,
    required this.medicationDosage,
    required this.quantity,
    required this.startDate,
    this.endDate,
  });

  final int id;
  final int medicationId;
  final String medicationName;
  final String medicationDosage;
  final int quantity;
  final String startDate;
  final String? endDate;

  factory ActiveAssignment.fromJson(Map<String, dynamic> json) => ActiveAssignment(
        id: _asInt(json['id']),
        medicationId: _asInt(json['medication_id']),
        medicationName: (json['medication_name'] as String?) ?? '',
        medicationDosage: (json['medication_dosage'] as String?) ?? '',
        quantity: _asInt(json['quantity']),
        startDate: (json['start_date'] as String?) ?? '',
        endDate: json['end_date'] as String?,
      );
}

class MedicineBox {
  const MedicineBox({
    required this.id,
    required this.boxNumber,
    required this.status,
    required this.ledStatus,
    required this.lockStatus,
    this.sensorStatus,
    this.handSensorStatus,
    this.distanceSensorStatus,
    this.activeAssignment,
  });

  final int id;
  final int boxNumber;
  final String status;
  final String ledStatus;
  final String lockStatus;
  final String? sensorStatus;
  final String? handSensorStatus;
  final String? distanceSensorStatus;
  final ActiveAssignment? activeAssignment;

  factory MedicineBox.fromJson(Map<String, dynamic> json) {
    final sensors = json['sensors'] is Map<String, dynamic>
        ? json['sensors'] as Map<String, dynamic>
        : const <String, dynamic>{};

    String? sensorValue(String key) {
      final value = json[key] ?? sensors[key];
      if (value == null) return null;
      final text = value.toString().trim();
      return text.isEmpty ? null : text;
    }

    return MedicineBox(
      id: _asInt(json['id']),
      boxNumber: _asInt(json['box_number']),
      status: (json['status'] as String?)?.trim().toLowerCase() ?? 'idle',
      ledStatus: (json['led_status'] as String?)?.trim().toUpperCase() ?? 'OFF',
      lockStatus: (json['lock_status'] as String?)?.trim().toUpperCase() ?? 'LOCKED',
      sensorStatus: sensorValue('sensor_status'),
      handSensorStatus: sensorValue('hand_sensor_status') ??
          sensorValue('hand_sensor') ??
          sensorValue('proximity_sensor_status'),
      distanceSensorStatus: sensorValue('distance_sensor_status') ??
          sensorValue('distance_sensor'),
      activeAssignment: json['active_assignment'] == null
          ? null
          : ActiveAssignment.fromJson(
              json['active_assignment'] as Map<String, dynamic>,
            ),
    );
  }
}

class DeviceStatus {
  const DeviceStatus({
    required this.isOnline,
    this.lastSeenAt,
    this.firmwareVersion,
    this.uptimeSeconds,
  });

  final bool isOnline;
  final DateTime? lastSeenAt;
  final String? firmwareVersion;
  final int? uptimeSeconds;

  factory DeviceStatus.fromJson(Map<String, dynamic> json) => DeviceStatus(
        isOnline: _asBool(json['is_online']),
        lastSeenAt: _asDate(json['last_seen_at']),
        firmwareVersion: json['firmware_version'] as String?,
        uptimeSeconds: json['uptime_seconds'] == null
            ? null
            : _asInt(json['uptime_seconds']),
      );
}

class DoseLog {
  const DoseLog({
    required this.id,
    required this.boxNumber,
    required this.medicationName,
    required this.medicationDosage,
    required this.scheduledAt,
    required this.status,
    this.scheduleId,
    this.medicationId,
    this.openedAt,
    this.confirmedAt,
    this.notes,
  });

  final int id;
  final int boxNumber;
  final String medicationName;
  final String medicationDosage;
  final DateTime scheduledAt;
  final String status;
  final int? scheduleId;
  final int? medicationId;
  final DateTime? openedAt;
  final DateTime? confirmedAt;
  final String? notes;

  bool get canConfirm => status == 'opened' || status == 'pending';

  /// Drawer movement alone does not prove that the medicine was taken.
  bool get isTaken =>
      status == 'confirmed' || status == 'taken' || status == 'late';

  bool get isMissed => status == 'missed' || status == 'unconfirmed';

  bool get isLate =>
      status == 'late' ||
      (isTaken && confirmedAt?.isAfter(scheduledAt) == true);

  factory DoseLog.fromJson(Map<String, dynamic> json) => DoseLog(
        id: _asInt(json['id']),
        boxNumber: _asInt(json['box_number']),
        medicationName: (json['medication_name'] as String?) ?? '',
        medicationDosage: (json['medication_dosage'] as String?) ?? '',
        scheduledAt:
            _asDate(json['scheduled_at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
        status: (json['status'] as String?)?.trim().toLowerCase() ?? 'pending',
        scheduleId: json['schedule_id'] == null ? null : _asInt(json['schedule_id']),
        medicationId:
            json['medication_id'] == null ? null : _asInt(json['medication_id']),
        openedAt: _asDate(json['opened_at']),
        confirmedAt: _asDate(json['confirmed_at']),
        notes: json['notes'] as String?,
      );
}

class DoseLogPage {
  const DoseLogPage({
    required this.logs,
    required this.page,
    required this.perPage,
    required this.total,
    required this.totalPages,
  });

  final List<DoseLog> logs;
  final int page;
  final int perPage;
  final int total;
  final int totalPages;

  factory DoseLogPage.fromJson(Map<String, dynamic> json) {
    final pagination = json['pagination'] is Map<String, dynamic>
        ? json['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawLogs = json['dose_logs'];
    final logs = rawLogs is List
        ? rawLogs
            .whereType<Map<String, dynamic>>()
            .map(DoseLog.fromJson)
            .toList(growable: false)
        : const <DoseLog>[];

    return DoseLogPage(
      logs: logs,
      page: _asInt(pagination['page']),
      perPage: _asInt(pagination['per_page']),
      total: _asInt(pagination['total']),
      totalPages: _asInt(pagination['total_pages']),
    );
  }
}
