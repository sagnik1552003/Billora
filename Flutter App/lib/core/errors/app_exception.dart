import 'dart:async';
import 'dart:io';

/// The only exception type that crosses the repository boundary.
///
/// Repositories translate SDK-specific errors (Hive, `http`, sockets) into
/// one of these subclasses, so controllers and widgets can `switch` on a
/// closed set and always have a user-presentable [message].
sealed class AppException implements Exception {
  const AppException(this.message, {this.cause});

  /// Safe to show to the shopkeeper.
  final String message;

  /// The original error, kept for logging and debugging only.
  final Object? cause;

  /// Whether retrying the same operation could plausibly succeed.
  bool get isRetryable => false;

  @override
  String toString() =>
      '$runtimeType: $message${cause == null ? '' : ' ($cause)'}';
}

/// Device offline, DNS failure, timeout — the request never got an answer.
final class NetworkException extends AppException {
  const NetworkException({String message = _offline, super.cause})
      : super(message);

  static const _offline =
      'Can\'t reach the server. Check your connection and try again.';

  @override
  bool get isRetryable => true;
}

/// The server answered, but with an error.
final class ServerException extends AppException {
  const ServerException(super.message, {super.cause, this.statusCode});

  final int? statusCode;

  @override
  bool get isRetryable => statusCode == null || statusCode! >= 500;
}

/// The on-device store couldn't be read or written (disk full, box closed).
final class StorageException extends AppException {
  const StorageException({super.cause})
      : super(
            'Couldn\'t save on this phone. Free up some storage and try again.');
}

/// Input rejected by a business rule before any request was made.
final class ValidationException extends AppException {
  const ValidationException(super.message);
}

/// The server returned data we could not interpret.
final class DataFormatException extends AppException {
  const DataFormatException(super.message, {super.cause});
}

/// Anything we did not anticipate. Still carries a safe message.
final class UnexpectedException extends AppException {
  const UnexpectedException({Object? cause})
      : super('Something went wrong. Please try again.', cause: cause);

  @override
  bool get isRetryable => true;
}

/// Maps transport-level errors common to every backend. SDK-specific errors
/// (Hive) are mapped by the code that knows the SDK.
AppException mapCommonError(Object error) {
  return switch (error) {
    AppException() => error,
    SocketException() ||
    TimeoutException() ||
    HttpException() =>
      NetworkException(cause: error),
    FormatException() => DataFormatException(
        'The server sent data Billora couldn\'t read.',
        cause: error),
    _ => UnexpectedException(cause: error),
  };
}

/// Human-readable message for any error that reaches the UI.
String messageFor(Object error) =>
    error is AppException ? error.message : const UnexpectedException().message;
