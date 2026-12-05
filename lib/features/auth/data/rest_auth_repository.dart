import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_client.dart';
import 'auth_repository.dart';

class RestAuthRepository implements AuthRepository {
  RestAuthRepository({
    required this.apiClient,
    this._fallback,
    SharedPreferences? preferences,
  }) : _prefs = preferences;

  static const _tokenKey = 'usus_jwt_token';
  final ApiClient apiClient;
  final AuthRepository? _fallback;
  final SharedPreferences? _prefs;

  static const _profileKey = 'usus_session_profile';
  AccountProfile? get savedProfile {
    final raw = _prefs?.getString(_profileKey);
    if (raw == null || apiClient.accessToken == null) return null;
    final data = jsonDecode(raw) as Map;
    if (data['base'] != apiClient.baseUrl) return null;
    return AccountProfile(
      data['first'],
      data['last'],
      data['email'],
      data['address'],
      userId: data['id'],
      role: (data['role'] as String?) ?? 'arrendador',
    );
  }

  String _normalizedBaseUrl() =>
      apiClient.baseUrl.replaceFirst(RegExp(r'/+$'), '');

  @override
  Future<void> logout() async {
    apiClient.setAccessToken(null);
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.remove(_profileKey);
    await prefs.remove(_tokenKey);
  }

  Future<void> _persistToken(String token, AccountProfile profile) async {
    apiClient.setAccessToken(token);
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.remove(_profileKey);
    await prefs.setString(_tokenKey, token);
    await prefs.setString(
      _profileKey,
      jsonEncode({
        'base': apiClient.baseUrl,
        'first': profile.firstName,
        'id': profile.userId,
        'last': profile.lastName,
        'email': profile.email,
        'address': profile.address,
        'role': profile.role,
      }),
    );
  }

  @override
  Future<AccountProfile> login(String email, String password) async {
    try {
      final uri = Uri.parse('${_normalizedBaseUrl()}/auth/login');
      final response = await apiClient.postJson(uri, {
        'correo': email.trim(),
        'password': password,
      });
      if (response is Map<String, dynamic>) {
        final token = response['access_token'] as String?;
        if (token == null || token.isEmpty) {
          throw const AuthFailure('La API no devolvió una sesión válida.');
        }

        final profile = AccountProfile(
          response['nombre'] ?? email.split('@').first,
          response['apellido'] ?? '',
          email.trim(),
          response['direccion'] ?? '',
          userId: response['user_id'],
          role: (response['role'] as String?) ?? 'arrendador',
        );
        await _persistToken(token, profile);
        return profile;
      }
      throw const AuthFailure('Respuesta inesperada del servidor.');
    } on ApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 400) {
        throw AuthFailure(error.message);
      }
      await logout();
      final fallback = _fallback;
      if (fallback == null) throw AuthFailure(error.message);
      return fallback.login(email, password);
    }
  }

  @override
  Future<AccountProfile> register(
    AccountProfile profile,
    String password,
  ) async {
    try {
      final uri = Uri.parse('${_normalizedBaseUrl()}/auth/register');
      final response = await apiClient.postJson(uri, {
        'nombre': profile.firstName.trim(),
        'apellido': profile.lastName.trim().isEmpty
            ? 'Usuario'
            : profile.lastName.trim(),
        'correo': profile.email.trim(),
        'telefono': '4490000000',
        'direccion': profile.address.trim(),
        'zona': 'Centro',
        'password': password,
        'rol': 'arrendador',
      });
      if (response is Map<String, dynamic>) {
        final token = response['access_token'] as String?;
        if (token == null || token.isEmpty) {
          throw const AuthFailure('La API no devolvió una sesión válida.');
        }
        final registered = AccountProfile(
          profile.firstName,
          profile.lastName,
          profile.email,
          profile.address,
          userId: response['user_id'],
          role: (response['role'] as String?) ?? 'arrendador',
        );
        await _persistToken(token, registered);
        return registered;
      }
      throw const AuthFailure('Respuesta inesperada al registrar.');
    } on ApiException catch (error) {
      if (error.statusCode == 409 || error.statusCode == 422) {
        throw AuthFailure(error.message);
      }
      await logout();
      final fallback = _fallback;
      if (fallback == null) throw AuthFailure(error.message);
      return fallback.register(profile, password);
    }
  }

  @override
  Future<AccountProfile> updateProfile(AccountProfile profile) async {
    try {
      final uri = Uri.parse('${_normalizedBaseUrl()}/auth/me');
      final response = await apiClient.patchJson(uri, {
        'nombre': profile.firstName.trim(),
        'apellido': profile.lastName.trim(),
        'direccion': profile.address.trim(),
      });
      if (response is Map<String, dynamic>) {
        final updated = AccountProfile(
          (response['nombre'] as String?) ?? profile.firstName.trim(),
          (response['apellido'] as String?) ?? profile.lastName.trim(),
          (response['email'] as String?) ?? profile.email,
          (response['direccion'] as String?) ?? profile.address.trim(),
          userId: response['user_id'] as int? ?? profile.userId,
          role: (response['role'] as String?) ?? profile.role,
        );
        final token = apiClient.accessToken;
        if (token != null && token.isNotEmpty) {
          await _persistToken(token, updated);
        }
        return updated;
      }
      throw const AuthFailure('Respuesta inesperada al actualizar perfil.');
    } on ApiException catch (error) {
      throw AuthFailure(error.message);
    }
  }
}
