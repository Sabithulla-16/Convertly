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

final class LocalOutOfMemoryError extends AppError {
  const LocalOutOfMemoryError({
    super.friendlyMessage = "This file is too large for your device's memory.",
    super.nextAction = 'Close other apps or try a smaller file.',
  });
}

final class LocalUnreadableFileError extends AppError {
  const LocalUnreadableFileError({
    super.friendlyMessage = "We couldn't read this file.",
    super.nextAction = "Check that the file isn't damaged and try again.",
  });
}

final class UnsupportedPdfFeatureError extends AppError {
  const UnsupportedPdfFeatureError({
    super.friendlyMessage =
        "This PDF uses a feature that isn't supported offline.",
    super.nextAction = 'Try another PDF file.',
  });
}

final class PdfPasswordError extends AppError {
  const PdfPasswordError({
    super.friendlyMessage = 'The PDF password is missing or incorrect.',
    super.nextAction = 'Enter the correct password and try again.',
  });
}

final class StorageFullError extends AppError {
  const StorageFullError({
    super.friendlyMessage = 'Your device storage is full.',
    super.nextAction = 'Free up some space and try again.',
  });
}

final class StoragePermissionDeniedError extends AppError {
  const StoragePermissionDeniedError({
    super.friendlyMessage =
        'Storage access is needed to save files to Downloads/Convertly.',
    super.nextAction = 'Allow storage access in Settings and try again.',
  });
}

final class StorageUnavailableError extends AppError {
  const StorageUnavailableError({
    super.friendlyMessage = 'Device storage is currently unavailable.',
    super.nextAction = 'Check your storage and try again.',
  });
}

final class DownloadInterruptedError extends AppError {
  const DownloadInterruptedError({
    super.friendlyMessage = 'The download was interrupted.',
    super.nextAction = 'Check your connection and retry.',
  });
}
