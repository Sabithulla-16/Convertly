/// Typed error taxonomy for Convertly with user-friendly messages and next actions.
sealed class AppError implements Exception {
  const AppError({
    required this.friendlyMessage,
    required this.nextAction,
  });

  final String friendlyMessage;
  final String nextAction;

  @override
  String toString() => 'AppError: $friendlyMessage ($nextAction)';
}

final class ValidationError extends AppError {
  const ValidationError({
    required super.friendlyMessage,
    super.nextAction = 'Check the selected file or format and try again.',
    this.code,
  });

  final String? code;
}

final class NetworkError extends AppError {
  const NetworkError({
    super.friendlyMessage = "We couldn't reach the server.",
    super.nextAction = 'Check your connection and try again.',
  });
}

final class OfflineError extends AppError {
  const OfflineError({
    super.friendlyMessage = "You're offline.",
    super.nextAction = 'Reconnect to the internet to convert files.',
  });
}

final class ServerBusyError extends AppError {
  const ServerBusyError({
    required this.retryAfterSeconds,
    super.friendlyMessage = 'Server is busy right now.',
    super.nextAction = 'Wait a moment and retry.',
  });

  final int retryAfterSeconds;
}

final class JobFailedError extends AppError {
  const JobFailedError({
    required super.friendlyMessage,
    super.nextAction = 'Try again or choose another output format.',
  });
}

final class ExpiredError extends AppError {
  const ExpiredError({
    super.friendlyMessage = 'This conversion has expired.',
    super.nextAction =
        'Files are deleted after 24 hours. Start a new conversion.',
  });
}

final class ContractMismatchError extends AppError {
  const ContractMismatchError({
    required this.field,
    required this.expected,
    required this.actual,
  }) : super(
         friendlyMessage: 'The server returned an unexpected response.',
         nextAction: 'Update the app or try again later.',
       );

  final String field;
  final String expected;
  final String actual;

  @override
  String toString() =>
      'ContractMismatchError(field: $field, expected: $expected, actual: $actual)';
}

final class UnknownError extends AppError {
  const UnknownError({
    required this.requestId,
    super.friendlyMessage = 'Something went wrong.',
    super.nextAction = 'Please try again.',
  });

  final String requestId;
}
