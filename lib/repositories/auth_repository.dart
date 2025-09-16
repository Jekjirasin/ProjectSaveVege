import 'package:safevege/config/api_service.dart';

class AuthRepository {
  final _api = ApiService.dio;

  Future<String> login(String username, String password) async {
    try {
      final res = await _api.post(
        '/shops/login',
        data: {
          'username': username,
          'password': password,
        },
      );
      // backend ตอบเป็น "Login success"
      return res.data.toString();
    } catch (e) {
      throw Exception("Login failed: $e");
    }
  }
}
