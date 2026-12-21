import 'package:shared_preferences/shared_preferences.dart';

/// Optional health, medical and emergency contact details stored locally on
/// the device per signed-in Firebase user.
///
/// The DoseNest REST API manages boxes, medications, schedules and dose logs
/// only, so these profile fields never leave the device.
class UserProfileData {
  const UserProfileData({
    this.phone = '',
    this.dateOfBirth = '',
    this.bloodType = '',
    this.allergies = '',
    this.conditions = '',
    this.doctorName = '',
    this.doctorPhone = '',
    this.emergencyName = '',
    this.emergencyPhone = '',
  });

  final String phone;
  final String dateOfBirth;
  final String bloodType;
  final String allergies;
  final String conditions;
  final String doctorName;
  final String doctorPhone;
  final String emergencyName;
  final String emergencyPhone;

  static const List<String> bloodTypes = <String>[
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];

  bool get hasHealthInfo =>
      phone.isNotEmpty ||
      dateOfBirth.isNotEmpty ||
      bloodType.isNotEmpty ||
      allergies.isNotEmpty ||
      conditions.isNotEmpty;

  bool get hasEmergencyOrDoctorInfo =>
      doctorName.isNotEmpty ||
      doctorPhone.isNotEmpty ||
      emergencyName.isNotEmpty ||
      emergencyPhone.isNotEmpty;

  DateTime? get parsedDateOfBirth {
    if (dateOfBirth.isEmpty) return null;
    final parts = dateOfBirth.split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return null;
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  int? ageInYears({DateTime? now}) {
    final dob = parsedDateOfBirth;
    if (dob == null) return null;
    final today = now ?? DateTime.now();
    var age = today.year - dob.year;
    final hadBirthday =
        today.month > dob.month ||
        (today.month == dob.month && today.day >= dob.day);
    if (!hadBirthday) age--;
    return age < 0 ? null : age;
  }

  UserProfileData copyWith({
    String? phone,
    String? dateOfBirth,
    String? bloodType,
    String? allergies,
    String? conditions,
    String? doctorName,
    String? doctorPhone,
    String? emergencyName,
    String? emergencyPhone,
  }) {
    return UserProfileData(
      phone: (phone ?? this.phone).trim(),
      dateOfBirth: (dateOfBirth ?? this.dateOfBirth).trim(),
      bloodType: (bloodType ?? this.bloodType).trim(),
      allergies: (allergies ?? this.allergies).trim(),
      conditions: (conditions ?? this.conditions).trim(),
      doctorName: (doctorName ?? this.doctorName).trim(),
      doctorPhone: (doctorPhone ?? this.doctorPhone).trim(),
      emergencyName: (emergencyName ?? this.emergencyName).trim(),
      emergencyPhone: (emergencyPhone ?? this.emergencyPhone).trim(),
    );
  }
}

class ProfilePreferences {
  const ProfilePreferences._();

  static String _prefix(String userKey) {
    final cleaned = userKey.trim();
    return cleaned.isEmpty ? 'profile_default_' : 'profile_${cleaned}_';
  }

  static Future<UserProfileData> load(String userKey) async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = _prefix(userKey);
    String read(String field) =>
        (prefs.getString('$prefix$field') ?? '').trim();

    return UserProfileData(
      phone: read('phone'),
      dateOfBirth: read('dob'),
      bloodType: read('blood_type'),
      allergies: read('allergies'),
      conditions: read('conditions'),
      doctorName: read('doctor_name'),
      doctorPhone: read('doctor_phone'),
      emergencyName: read('emergency_name'),
      emergencyPhone: read('emergency_phone'),
    );
  }

  static Future<void> save(String userKey, UserProfileData data) async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = _prefix(userKey);
    Future<void> write(String field, String value) async {
      final trimmed = value.trim();
      if (trimmed.isEmpty) {
        await prefs.remove('$prefix$field');
      } else {
        await prefs.setString('$prefix$field', trimmed);
      }
    }

    await write('phone', data.phone);
    await write('dob', data.dateOfBirth);
    await write('blood_type', data.bloodType);
    await write('allergies', data.allergies);
    await write('conditions', data.conditions);
    await write('doctor_name', data.doctorName);
    await write('doctor_phone', data.doctorPhone);
    await write('emergency_name', data.emergencyName);
    await write('emergency_phone', data.emergencyPhone);
  }
}
