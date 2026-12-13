import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Ambil JSON dari URL. Gagal otomatis kalau server lama banget nyahut (default 12 detik).
Future<dynamic> getJson(
  String url, {
  String method = 'GET',
  Map<String, String>? headers,
  String? body,
  Duration timeout = const Duration(seconds: 12),
}) async {
  final uri = Uri.parse(url);
  final http.Response res = method == 'POST'
      ? await http.post(uri, headers: headers, body: body).timeout(timeout)
      : await http.get(uri, headers: headers).timeout(timeout);
  if (res.statusCode < 200 || res.statusCode >= 300) {
    throw Exception('HTTP ${res.statusCode}');
  }
  return jsonDecode(utf8.decode(res.bodyBytes));
}
