import 'api_exception.dart';

class AsoudApiResponse<T> {
  const AsoudApiResponse({required this.data, required this.apiVersion});

  factory AsoudApiResponse.fromFrappe(
    Map<String, dynamic> body,
    T Function(Object? value) decode,
  ) {
    final message = body['message'];
    if (message is! Map) throw const ApiException.protocol();
    return AsoudApiResponse<T>.parse(Map<String, dynamic>.from(message), decode);
  }

  factory AsoudApiResponse.parse(
    Map<String, dynamic> body,
    T Function(Object? value) decode,
  ) {
    if (body['ok'] != true) {
      final error = body['error'];
      if (error is! Map) throw const ApiException.protocol();
      final message = error['message']?.toString();
      throw ApiException(
        message: message ?? 'خطای نامشخص سرور',
        kind: ApiFailureKind.validation,
        code: error['code'] is String ? error['code'] as String : null,
      );
    }

    final meta = body['meta'];
    final version = meta is Map ? meta['api_version']?.toString() : null;
    return AsoudApiResponse<T>(
      data: decode(body['data']),
      apiVersion: version ?? 'v1',
    );
  }

  final T data;
  final String apiVersion;
}
