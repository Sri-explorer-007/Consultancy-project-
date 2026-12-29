import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:http/http.dart' as http;

/// REST API client for the shared Peramman Parcel Service backend.
/// Configure baseUrl at build time via:
///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
class ApiClient {
  ApiClient({String? baseUrl}) : baseUrl = baseUrl ?? _resolveDefaultBaseUrl();

  static String _resolveDefaultBaseUrl() {
    const defined = String.fromEnvironment('API_BASE_URL');
    if (defined.isNotEmpty) return defined;
    if (kIsWeb) {
      final origin = Uri.base.origin;
      final port = Uri.base.port;
      if (origin.startsWith('http') &&
          (port == 8085 || port == 8000 || port == 8080 || port == 80 || port == 443 || !Uri.base.hasPort)) {
        return origin;
      }
      return 'http://127.0.0.1:8085';
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8085';
    }
    return 'http://127.0.0.1:8085';
  }

  final String baseUrl;
  String? _token;

  void setToken(String? token) => _token = token;
  String? get token => _token;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic> decoded = <String, dynamic>{};
    if (res.body.isNotEmpty) {
      final parsed = jsonDecode(res.body);
      if (parsed is Map<String, dynamic>) {
        decoded = parsed;
      }
    }
    if (res.statusCode >= 400) {
      final msg = decoded['detail'] ?? decoded['error'];
      if (msg != null) {
        throw ApiException(msg.toString(), res.statusCode);
      }
      throw Exception('Backend unavailable (HTTP ${res.statusCode})');
    }
    return decoded;
  }

  Future<Map<String, dynamic>> post(
      String path, Map<String, dynamic> body) async {
    final res = await http
        .post(Uri.parse('$baseUrl$path'),
            headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 15));
    return _decode(res);
  }

  Future<Map<String, dynamic>> get(String path) async {
    final res = await http
        .get(Uri.parse('$baseUrl$path'), headers: _headers)
        .timeout(const Duration(seconds: 15));
    return _decode(res);
  }

  Future<Uint8List> getBytes(String path) async {
    final headers = <String, String>{
      'Accept': 'application/pdf',
      if (_token != null) 'Authorization': 'Bearer $_token',
    };
    final res = await http
        .get(Uri.parse('$baseUrl$path'), headers: headers)
        .timeout(const Duration(seconds: 30));
    if (res.statusCode >= 400) {
      try {
        final parsed = jsonDecode(utf8.decode(res.bodyBytes));
        if (parsed is Map<String, dynamic>) {
          final msg = parsed['detail'] ?? parsed['error'];
          if (msg != null) {
            throw ApiException(msg.toString(), res.statusCode);
          }
        }
      } catch (e) {
        if (e is ApiException) rethrow;
      }
      throw ApiException(
          'Failed to download PDF (HTTP ${res.statusCode}).', res.statusCode);
    }
    return res.bodyBytes;
  }

  Future<Map<String, dynamic>> put(
      String path, Map<String, dynamic> body) async {
    final res = await http
        .put(Uri.parse('$baseUrl$path'),
            headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 4));
    return _decode(res);
  }

  Future<Map<String, dynamic>> patch(
      String path, Map<String, dynamic> body) async {
    final res = await http
        .patch(Uri.parse('$baseUrl$path'),
            headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 4));
    return _decode(res);
  }

  Future<Map<String, dynamic>> delete(String path) async {
    final res = await http
        .delete(Uri.parse('$baseUrl$path'), headers: _headers)
        .timeout(const Duration(seconds: 4));
    return _decode(res);
  }
}

class ApiException implements Exception {
  final String message;
  final int statusCode;
  ApiException(this.message, this.statusCode);
  @override
  String toString() => message;
}
