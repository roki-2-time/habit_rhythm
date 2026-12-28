import 'dart:convert';

import 'package:dio/dio.dart';

class EmailCodeException implements Exception {
  const EmailCodeException(this.code);
  final String code;
}

class EmailCodeService {
  EmailCodeService(this.endpoint)
      : _client = Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 30),
        ));

  final String endpoint;
  final Dio _client;

  Future<Map<String, dynamic>> call(
    String action,
    Map<String, String> payload,
  ) async {
    final url = Uri.tryParse(endpoint);
    if (url == null ||
        url.scheme != 'https' ||
        url.host != 'script.google.com' ||
        !url.path.startsWith('/macros/s/') ||
        !url.path.endsWith('/exec')) {
      throw const EmailCodeException('server-not-configured');
    }
    try {
      var response = await _client.postUri<Object?>(
        url,
        data: jsonEncode({'action': action, ...payload}),
        options: Options(
          contentType: 'text/plain; charset=utf-8',
          validateStatus: (status) =>
              status == 200 || status == 302 || status == 303,
        ),
      );
      if (response.statusCode == 302 || response.statusCode == 303) {
        final next = Uri.tryParse(response.headers.value('location') ?? '');
        if (next == null ||
            next.scheme != 'https' ||
            next.host != 'script.googleusercontent.com') {
          throw const EmailCodeException('unavailable');
        }
        response = await _client.getUri<Object?>(next);
      }
      final data = response.data;
      if (data is Map<String, dynamic>) {
        final error = data['error'];
        if (error is String) throw EmailCodeException(error);
        final result = data['result'];
        if (result is Map<String, dynamic>) return result;
      }
    } on DioException catch (_) {
      throw const EmailCodeException('unavailable');
    }
    throw const EmailCodeException('unavailable');
  }

  void close() => _client.close(force: true);
}
