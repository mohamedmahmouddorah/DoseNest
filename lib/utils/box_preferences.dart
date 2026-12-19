import 'package:shared_preferences/shared_preferences.dart';

/// Local, one-time box labels.
///
/// The REST API seeds three physical boxes (`box_number` 1..3) and exposes no
/// write endpoint for them, so names are kept on the device. Box numbers,
/// status and assignments always come from the API.
class BoxPreferences {
  const BoxPreferences._();

  static const int boxCount = 3;
  static const String _configuredKey = 'boxes_setup_done';
  static const String _labelPrefix = 'box_label_';

  static Future<bool> isConfigured() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_configuredKey) ?? false;
  }

  static Future<Map<int, String>> loadLabels() async {
    final prefs = await SharedPreferences.getInstance();
    return <int, String>{
      for (var number = 1; number <= boxCount; number++)
        number: _clean(prefs.getString('$_labelPrefix$number')) ??
            'Box $number',
    };
  }

  static Future<void> saveLabels(Map<int, String> labels) async {
    final prefs = await SharedPreferences.getInstance();
    for (final entry in labels.entries) {
      final value = _clean(entry.value);
      if (value != null) {
        await prefs.setString('$_labelPrefix${entry.key}', value);
      }
    }
    await prefs.setBool(_configuredKey, true);
  }

  static String? _clean(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}
