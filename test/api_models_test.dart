import 'package:dosenest/api/api_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Dose Nest API models', () {
    test('parses boxes and device status defensively', () {
      final box = MedicineBox.fromJson(<String, dynamic>{
        'id': 2,
        'box_number': 2,
        'status': 'open',
        'led_status': 'GREEN',
        'lock_status': 'UNLOCKED',
        'sensor_status': 'AVAILABLE',
        'sensors': <String, dynamic>{
          'hand_sensor_status': 'DETECTED',
          'distance_sensor_status': 'OK',
        },
        'active_assignment': <String, dynamic>{
          'id': 7,
          'medication_id': 3,
          'medication_name': 'Metformin',
          'medication_dosage': '500mg',
          'quantity': 14,
          'start_date': '2026-12-18',
          'end_date': '2026-12-31',
        },
      });
      final device = DeviceStatus.fromJson(<String, dynamic>{
        'is_online': 1,
        'last_seen_at': '2026-12-18T12:00:10Z',
        'firmware_version': '1.0.0',
        'uptime_seconds': '3600',
      });

      expect(box.boxNumber, 2);
      expect(box.lockStatus, 'UNLOCKED');
      expect(box.sensorStatus, 'AVAILABLE');
      expect(box.handSensorStatus, 'DETECTED');
      expect(box.distanceSensorStatus, 'OK');
      expect(box.activeAssignment?.medicationName, 'Metformin');
      expect(device.isOnline, isTrue);
      expect(device.lastSeenAt, isNotNull);
      expect(device.uptimeSeconds, 3600);
    });

    test('parses paginated dose logs and status flags', () {
      final page = DoseLogPage.fromJson(<String, dynamic>{
        'dose_logs': <dynamic>[
          <String, dynamic>{
            'id': 11,
            'box_number': 1,
            'medication_name': 'Aspirin',
            'medication_dosage': '100mg',
            'scheduled_at': '2026-12-18T10:00:00Z',
            'opened_at': '2026-12-18T10:00:20Z',
            'confirmed_at': null,
            'status': 'opened',
          },
        ],
        'pagination': <String, dynamic>{
          'page': 1,
          'per_page': 20,
          'total': 1,
          'total_pages': 1,
        },
      });

      expect(page.logs, hasLength(1));
      expect(page.total, 1);
      expect(page.logs.first.canConfirm, isTrue);
      expect(page.logs.first.openedAt, isNotNull);
      expect(page.logs.first.confirmedAt, isNull);
    });

    test('normalizes explicit taken, late, and unconfirmed dose states', () {
      DoseLog parseStatus(String status) => DoseLog.fromJson(<String, dynamic>{
        'id': 12,
        'box_number': 1,
        'medication_name': 'Aspirin',
        'medication_dosage': '100mg',
        'scheduled_at': '2026-12-18T10:00:00Z',
        'confirmed_at': '2026-12-18T10:15:00Z',
        'status': status,
      });

      final taken = parseStatus(' TAKEN ');
      final late = parseStatus('LATE');
      final unconfirmed = parseStatus('UNCONFIRMED');

      expect(taken.isTaken, isTrue);
      expect(late.isTaken, isTrue);
      expect(late.isLate, isTrue);
      expect(unconfirmed.isMissed, isTrue);
    });

    test('parses weekdays from lists and legacy comma strings', () {
      final fromList = Schedule.fromJson(<String, dynamic>{
        'id': 4,
        'assignment_id': 2,
        'scheduled_time': '20:00:00',
        'days_of_week': <dynamic>[1, 3, 7, 9],
        'is_active': true,
      });
      final fromString = Schedule.fromJson(<String, dynamic>{
        'id': 5,
        'assignment_id': 2,
        'scheduled_time': '08:30',
        'days_of_week': '2,4,6',
        'is_active': false,
      });

      expect(fromList.daysOfWeek, <int>[1, 3, 7]);
      expect(fromList.scheduledTime, '20:00');
      expect(fromString.daysOfWeek, <int>[2, 4, 6]);
      expect(fromList.copyWith(isActive: false).daysOfWeek, <int>[1, 3, 7]);
    });

    test('builds write payloads', () {
      final medication = Medication(
        id: 0,
        name: 'Vitamin D',
        dosage: '1 capsule',
        description: null,
      );
      final assignment = Assignment(
        id: 0,
        medicationId: 9,
        boxId: 3,
        quantity: 30,
        startDate: '2026-12-18',
        endDate: null,
        isActive: true,
      );

      expect(medication.toPayload()['name'], 'Vitamin D');
      expect(assignment.toPayload()['box_id'], 3);
      expect(assignment.copyWith(isActive: false).isActive, isFalse);
      expect(assignment.toPayload()['is_active'], isTrue);
    });
  });
}
