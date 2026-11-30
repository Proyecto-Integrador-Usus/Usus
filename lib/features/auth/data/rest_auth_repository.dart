import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_client.dart';
import 'auth_repository.dart';

class RestAuthRepository implements AuthRepository {
  RestAuthRepository({
    required this.apiClient,
    AuthRepository? fallback,
    SharedPreferences? preferences,
  }) : _fallback = fallback ?? DemoAuthRepository(),
       _prefs = preferences;

  static const _tokenKey = 'usus_jwt_token';
  final ApiClient apiClient;
  final AuthRepository _fallback;
  final SharedPreferences? _prefs;

  String _normalizedBaseUrl() =>
      apiClient.baseUrl.replaceFirst(RegExp(r'/+$'), '');

  @override
  Future<void> logout() async {
    apiClient.setAccessToken(null);
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  Future<void> _persistToken(String token) async {
    apiClient.setAccessToken(token);
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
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
        await _persistToken(token);
        final zona = response['zona'] as String? ?? 'Centro';
        return AccountProfile(
          email.split('@').first,
          '',
          email.trim(),
          'Zona $zona, Aguascalientes',
        );
      }
      throw const AuthFailure('Respuesta inesperada del servidor.');
    } on ApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 400) {
        throw AuthFailure(error.message);
      }
      await logout();
      return _fallback.login(email, password);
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
        await _persistToken(token);
        return profile;
      }
      throw const AuthFailure('Respuesta inesperada al registrar.');
    } on ApiException catch (error) {
      if (error.statusCode == 409 || error.statusCode == 422) {
        throw AuthFailure(error.message);
      }
      await logout();
      return _fallback.register(profile, password);
    }
  }
}
