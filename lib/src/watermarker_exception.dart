/// Exception thrown when native watermark processing fails.
class WatermarkerException implements Exception {
  /// Creates a [WatermarkerException] with a descriptive [message] and optional [cause].
  const WatermarkerException(this.message, {this.cause});

  /// Human-readable description of the failure.
  final String message;

  /// Optional underlying exception or error object.
  final Object? cause;

  @override
  String toString() {
    if (cause == null) {
      return 'WatermarkerException: $message';
    }
    return 'WatermarkerException: $message (cause: $cause)';
  }
}
