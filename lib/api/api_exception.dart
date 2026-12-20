/// Typed API failure carrying the HTTP status and optional field errors.
class ApiException implements Exception {
  const ApiException(
    this.statusCode,
    this.message, [
    this.errors = const <String, List<String>>{},
  ]);

  final int statusCode;
  final String message;
  final Map<String, List<String>> errors;

  bool get isConflict => statusCode == 409;
  bool get isValidation => statusCode == 422;
  bool get isUnauthorized => statusCode == 401 || statusCode == 403;
  bool get isOffline => statusCode == 0 || statusCode == 408 || statusCode == 503;

  /// First field error, if any. Useful for compact SnackBar messages.
  String? get firstFieldError {
    for (final entry in errors.entries) {
      if (entry.value.isNotEmpty) return entry.value.first;
    }
    return null;
  }

  @override
  String toString() => 'ApiException($statusCode): $message';
}
