import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class ApiClient {
  ApiClient({String? baseUrl}) : baseUrl = baseUrl ?? _defaultBaseUrl;

  static final _defaultBaseUrl =
      const String.fromEnvironment('API_BASE_URL').isNotEmpty
      ? const String.fromEnvironment('API_BASE_URL')
      : 'http://10.0.2.2:8000';

  final String baseUrl;
  String? token;

  Future<dynamic> get(String path) async {
    final response = await http.get(_uri(path), headers: _headers());
    return _decode(response);
  }

  Future<String> getText(String path) async {
    final response = await http.get(_uri(path), headers: _headers());
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decode(response);
    }
    return response.body;
  }

  Future<dynamic> post(String path, Map<String, dynamic> body) async {
    final response = await http.post(
      _uri(path),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return _decode(response);
  }

  Future<dynamic> patch(String path, Map<String, dynamic> body) async {
    final response = await http.patch(
      _uri(path),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return _decode(response);
  }

  Future<void> delete(String path) async {
    final response = await http.delete(_uri(path), headers: _headers());
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decode(response);
    }
  }

  Future<Uint8List> getBytes(String path) async {
    final response = await http.get(_uri(path), headers: _headers());
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final data = response.body.isEmpty ? null : jsonDecode(response.body);
      final message = data is Map<String, dynamic> ? data['detail'] : null;
      throw ApiException(
        message?.toString() ?? 'Request failed (${response.statusCode})',
        response.statusCode,
      );
    }
    return response.bodyBytes;
  }

  Future<dynamic> uploadFile(
    String path, {
    required String filename,
    required Uint8List bytes,
    required Map<String, String> fields,
  }) async {
    return postForm(path, fields: fields, filename: filename, bytes: bytes);
  }

  Future<dynamic> postForm(
    String path, {
    required Map<String, String> fields,
    String? filename,
    Uint8List? bytes,
  }) async {
    final request = http.MultipartRequest('POST', _uri(path))
      ..headers.addAll({
        'ngrok-skip-browser-warning': 'true',
        if (token != null) 'Authorization': 'Bearer $token',
      })
      ..fields.addAll(fields);
    if (filename != null && bytes != null) {
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: filename),
      );
    }
    final response = await http.Response.fromStream(await request.send());
    return _decode(response);
  }

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Map<String, String> _headers() => {
    'Content-Type': 'application/json',
    'ngrok-skip-browser-warning': 'true',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  dynamic _decode(http.Response response) {
    final data = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = data is Map<String, dynamic> ? data['detail'] : null;
      throw ApiException(
        message?.toString() ?? 'Request failed (${response.statusCode})',
        response.statusCode,
      );
    }
    return data;
  }
}

class ApiException implements Exception {
  const ApiException(this.message, this.statusCode);
  final String message;
  final int statusCode;
  @override
  String toString() => message;
}
