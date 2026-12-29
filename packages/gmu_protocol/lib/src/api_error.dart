import 'json.dart';

/// Reasons a request can fail that the app reacts to differently.
enum ErrorCode {
  invalid(400),
  unauthenticated(401),
  forbidden(403),
  notFound(404),
  conflict(409),
  tooLarge(413),
  rateLimited(429),
  internal(500);

  const ErrorCode(this.status);

  final int status;

  static ErrorCode parse(String? name) => values.firstWhere(
    (code) => code.name == name,
    orElse: () => ErrorCode.internal,
  );
}

/// An error whose [message] is written for the person using the app.
class ApiError implements Exception {
  const ApiError(this.code, this.message);

  factory ApiError.fromJson(Json json) {
    final error = json.read<Json>('error');
    return ApiError(
      ErrorCode.parse(error['code'] as String?),
      error.read<String>('message'),
    );
  }

  final ErrorCode code;
  final String message;

  Json toJson() => {
    'error': {'code': code.name, 'message': message},
  };

  @override
  String toString() => 'ApiError(${code.name}): $message';
}
