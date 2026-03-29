class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final dynamic data;

  ApiException({required this.message, this.statusCode, this.data});

  /// True if server returned 401 (token expired/invalid)
  bool get isUnauthorized => statusCode == 401;

  /// True if server returned 403 (forbidden)
  bool get isForbidden => statusCode == 403;

  /// True if server returned 500+ (server error)
  bool get isServerError => (statusCode ?? 0) >= 500;

  /// True if the request never reached the server
  bool get isNetworkError => statusCode == null;

  @override
  String toString() => 'ApiException($statusCode): $message';

  /// Extract a user-friendly error message from typical DRF responses
  static String extractMessage(dynamic responseBody) {
    if (responseBody == null) return 'Unknown error occurred.';

    if (responseBody is String) {
      if (responseBody.trim().startsWith('<html') ||
          responseBody.trim().startsWith('<!DOCTYPE')) {
        return 'Server connection error. Please try again later.';
      }
      return responseBody;
    }

    if (responseBody is Map) {
      // DRF ValidationError: {"field": ["error1", "error2"]}
      // Or: {"error": "message"}
      // Or: {"detail": "message"}
      // Or: {"non_field_errors": ["message"]}

      if (responseBody.containsKey('error')) {
        return responseBody['error'].toString();
      }
      if (responseBody.containsKey('detail')) {
        return responseBody['detail'].toString();
      }
      if (responseBody.containsKey('message')) {
        return responseBody['message'].toString();
      }
      if (responseBody.containsKey('non_field_errors')) {
        final errors = responseBody['non_field_errors'];
        if (errors is List && errors.isNotEmpty) {
          return errors.first.toString();
        }
      }

      // Concatenate all field errors
      final messages = <String>[];
      responseBody.forEach((key, value) {
        if (value is List) {
          messages.addAll(value.map((e) => '$key: $e'));
        } else {
          messages.add('$key: $value');
        }
      });
      if (messages.isNotEmpty) return messages.join('\n');
    }

    return 'An unexpected error occurred.';
  }
}
