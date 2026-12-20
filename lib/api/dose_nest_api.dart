import 'api_client.dart';
import 'api_models.dart';

/// Endpoint layer for the Flutter app (APP_API_KEY scope).
///
/// Firebase remains responsible only for sign-in; all medication/device data
/// lives in the Dose Nest API.
class DoseNestApi {
  DoseNestApi({ApiClient? client}) : _client = client ?? ApiClient();

  static final DoseNestApi instance = DoseNestApi();

  final ApiClient _client;

  // ---------------------------------------------------------------- boxes
  Future<({List<MedicineBox> boxes, DeviceStatus device})> getBoxes() async {
    final data = await _client.request('GET', '/api/boxes') as Map<String, dynamic>;
    return (
      boxes: _list(data['boxes']).map(MedicineBox.fromJson).toList(growable: false),
      device: DeviceStatus.fromJson(
        (data['device_status'] as Map<String, dynamic>?) ?? const <String, dynamic>{},
      ),
    );
  }

  // ----------------------------------------------------------- medications
  Future<List<Medication>> getMedications() async {
    final data = await _client.request('GET', '/api/medications') as Map<String, dynamic>;
    return _list(data['medications']).map(Medication.fromJson).toList(growable: false);
  }

  Future<Medication> createMedication(Medication medication) async {
    final data = await _client.request(
      'POST',
      '/api/medications',
      body: medication.toPayload(),
    ) as Map<String, dynamic>;
    return Medication.fromJson(data);
  }

  Future<Medication> updateMedication(int id, Medication medication) async {
    final data = await _client.request(
      'PUT',
      '/api/medications/$id',
      body: medication.toPayload(),
    ) as Map<String, dynamic>;
    return Medication.fromJson(data);
  }

  Future<void> deleteMedication(int id) =>
      _client.request('DELETE', '/api/medications/$id');

  /// Removes assignments first (schedules cascade), then the medication.
  ///
  /// The API still rejects deletion when dose history references the medicine;
  /// callers should surface that conflict clearly in the UI.
  Future<void> deleteMedicationCascade(int medicationId) async {
    final assignments = await getAssignments(medicationId: medicationId);
    for (final assignment in assignments) {
      await deleteAssignment(assignment.id);
    }
    await deleteMedication(medicationId);
  }

  // ----------------------------------------------------------- assignments
  Future<List<Assignment>> getAssignments({
    int? boxId,
    int? medicationId,
    bool? isActive,
  }) async {
    final data = await _client.request(
      'GET',
      '/api/assignments',
      queryParameters: <String, String>{
        if (boxId != null) 'box_id': '$boxId',
        if (medicationId != null) 'medication_id': '$medicationId',
        if (isActive != null) 'is_active': '$isActive',
      },
    ) as Map<String, dynamic>;
    return _list(data['assignments']).map(Assignment.fromJson).toList(growable: false);
  }

  Future<Assignment> createAssignment(Assignment assignment) async {
    final data = await _client.request(
      'POST',
      '/api/assignments',
      body: assignment.toPayload(),
    ) as Map<String, dynamic>;
    return Assignment.fromJson(data);
  }

  Future<Assignment> updateAssignment(int id, Assignment assignment) async {
    final data = await _client.request(
      'PUT',
      '/api/assignments/$id',
      body: assignment.toPayload(),
    ) as Map<String, dynamic>;
    return Assignment.fromJson(data);
  }

  Future<void> deleteAssignment(int id) =>
      _client.request('DELETE', '/api/assignments/$id');

  // ------------------------------------------------------------- schedules
  Future<List<Schedule>> getSchedules({int? assignmentId, bool? isActive}) async {
    final data = await _client.request(
      'GET',
      '/api/schedules',
      queryParameters: <String, String>{
        if (assignmentId != null) 'assignment_id': '$assignmentId',
        if (isActive != null) 'is_active': '$isActive',
      },
    ) as Map<String, dynamic>;
    return _list(data['schedules']).map(Schedule.fromJson).toList(growable: false);
  }

  Future<Schedule> createSchedule(Schedule schedule) async {
    final data = await _client.request(
      'POST',
      '/api/schedules',
      body: schedule.toPayload(),
    ) as Map<String, dynamic>;
    return Schedule.fromJson(data);
  }

  Future<Schedule> updateSchedule(int id, Schedule schedule) async {
    final data = await _client.request(
      'PUT',
      '/api/schedules/$id',
      body: schedule.toPayload(),
    ) as Map<String, dynamic>;
    return Schedule.fromJson(data);
  }

  Future<void> deleteSchedule(int id) =>
      _client.request('DELETE', '/api/schedules/$id');

  // ------------------------------------------------------------- dose logs
  Future<DoseLogPage> getDoseLogs({
    String? date,
    String? status,
    int? boxId,
    int? medicationId,
    int page = 1,
    int perPage = 20,
  }) async {
    final data = await _client.request(
      'GET',
      '/api/dose-logs',
      queryParameters: <String, String>{
        'date': ?date,
        'status': ?status,
        if (boxId != null) 'box_id': '$boxId',
        if (medicationId != null) 'medication_id': '$medicationId',
        'page': '$page',
        'per_page': '$perPage',
      },
    ) as Map<String, dynamic>;
    return DoseLogPage.fromJson(data);
  }

  /// Hardware `opened` and patient `confirmed` are intentionally separate.
  Future<DoseLog> confirmDose(int doseLogId, {String? notes}) async {
    final data = await _client.request(
      'POST',
      '/api/dose-logs/$doseLogId/confirm',
      body: <String, dynamic>{'notes': notes},
    ) as Map<String, dynamic>;
    return DoseLog.fromJson(data);
  }

  static Iterable<Map<String, dynamic>> _list(Object? value) {
    if (value is! List) return const <Map<String, dynamic>>[];
    return value.whereType<Map<String, dynamic>>();
  }
}
