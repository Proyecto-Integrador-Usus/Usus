import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({
    required this.baseUrl,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 8),
  }) : _client = httpClient ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  final Duration timeout;
  String? _accessToken;

  String? get accessToken => _accessToken;

  void setAccessToken(String? token) {
    _accessToken = token;
  }

  Map<String, String> _headers() => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    if (_accessToken != null && _accessToken!.isNotEmpty)
      'Authorization': 'Bearer $_accessToken',
  };

  Future<Object?> getJson(Uri uri) async {
    try {
      final response = await _client.get(uri, headers: _headers()).timeout(timeout);
      return _decodeResponse(response);
    } on TimeoutException {
      throw const ApiException('Tiempo de espera agotado al conectar con el servidor.');
    } on ApiException {
      rethrow;
    } catch (error) {
      throw ApiException('No se pudo conectar con el servidor: $error');
    }
  }

  Future<void> deleteJson(Uri uri) async {
    final response = await _client.delete(uri, headers: _headers()).timeout(timeout);
    _decodeResponse(response);
  }

  Future<Object?> postJson(Uri uri, Map<String, dynamic> body) async {
    try {
      final response = await _client
          .post(uri, headers: _headers(), body: jsonEncode(body))
          .timeout(timeout);
      return _decodeResponse(response);
    } on TimeoutException {
      throw const ApiException('Tiempo de espera agotado al enviar datos al servidor.');
    } on ApiException {
      rethrow;
    } catch (error) {
      throw ApiException('No se pudo conectar con el servidor: $error');
    }
  }

  Future<Object?> patchJson(Uri uri, Map<String, dynamic> body) async {
    try {
      final response = await _client
          .patch(uri, headers: _headers(), body: jsonEncode(body))
          .timeout(timeout);
      return _decodeResponse(response);
    } on TimeoutException {
      throw const ApiException('Tiempo de espera agotado al actualizar datos.');
    } on ApiException {
      rethrow;
    } catch (error) {
      throw ApiException('No se pudo conectar con el servidor: $error');
    }
  }

  Object? _decodeResponse(http.Response response) {
    final text = utf8.decode(response.bodyBytes);
    final decoded = text.isNotEmpty ? jsonDecode(text) : null;
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }
    final detail = decoded is Map<String, dynamic> ? decoded['detail'] : null;
    throw ApiException(
      detail is String && detail.isNotEmpty
          ? detail
          : 'Error del servidor (${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }
}
