import 'package:flutter/foundation.dart';

/// Runtime configuration for the Dose Nest REST API.
///
/// Override in release builds with a dart-define:
///   flutter run --dart-define=DOSE_NEST_APP_KEY=YOUR_KEY
///   flutter build apk --dart-define=DOSE_NEST_BASE_URL=https://example.com --dart-define=DOSE_NEST_APP_KEY=YOUR_KEY
class ApiConfig {
  const ApiConfig._();

  static const String _configuredBaseUrl =
      String.fromEnvironment('DOSE_NEST_BASE_URL');

  static String get baseUrl {
    if (_configuredBaseUrl.isNotEmpty) return _configuredBaseUrl;
    if (kIsWeb) return 'http://localhost:8090';
    return 'https://dose-nest-api.cloider.app';
  }

  static const String appApiKey = String.fromEnvironment(
    'DOSE_NEST_APP_KEY',
    defaultValue: '1582d7896899d62568f7c9a03c2cb16eb7ab1de893eaad03',
  );

  /// True when the app targets the local development proxy (Flutter web).
  ///
  /// Used to explain connection failures with an actionable message instead
  /// of a generic "unable to load" error.
  static bool get usesLocalProxy =>
      baseUrl.startsWith('http://localhost') ||
      baseUrl.startsWith('http://127.0.0.1');

  static const Duration timeout = Duration(seconds: 10);
  static const int maxRetries = 2;
}
