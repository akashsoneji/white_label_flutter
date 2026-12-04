import 'dart:io';

/// Standard API envelope used across HTTP helpers and repositories.
class ApiResponse<T> {
  final bool success;
  final String? message;
  final T? data;

  /// HTTP status of the answer; null when no answer came back.
  final int? statusCode;

  ApiResponse({
    required this.success,
    this.message,
    this.data,
    this.statusCode,
  });

  factory ApiResponse.success(T data, {int? statusCode}) =>
      ApiResponse(success: true, data: data, statusCode: statusCode);

  factory ApiResponse.error(String message, {T? data, int? statusCode}) =>
      ApiResponse(
        success: false,
        message: message,
        data: data,
        statusCode: statusCode,
      );
}

/// One file + metadata for multi-file uploads.
class FileUploadData {
  final File file;
  final String documentType;
  final String subdocumentType;

  FileUploadData({
    required this.file,
    required this.documentType,
    required this.subdocumentType,
  });
}
