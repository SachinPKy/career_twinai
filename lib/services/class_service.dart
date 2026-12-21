import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_service.dart';
import 'opportunity_match.dart';

class ClassService {
  static Future<dynamic> _request(String path, String method,
      [RecordMap? body]) async {
    final request =
        http.Request(method, Uri.parse('${ApiService.baseUrl}$path'));
    request.headers.addAll(await ApiService.authHeaders());
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }
    final response = await request
        .send()
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 45));
    final result = jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode != 200) {
      final detail = result is Map ? result['detail'] : null;
      throw StateError(
          detail is String ? detail : 'Check your entries and try again.');
    }
    return result;
  }

  static Future<void> enroll() async {
    await _request('/campus/account', 'POST');
  }

  static Future<List<RecordMap>> list() async =>
      (await _request('/classes', 'GET') as List).cast<RecordMap>();
  static Future<List<RecordMap>> people([String? code]) async =>
      (await _request(
                  '/classes/people${code == null ? '' : '?code=$code'}', 'GET')
              as List)
          .cast<RecordMap>();
  static Future<RecordMap> record(String code, String uid) async =>
      await _request(
              '/classes/$code/members/${Uri.encodeComponent(uid)}', 'GET')
          as RecordMap;
  static Future<RecordMap> create(String name) async =>
      await _request('/classes', 'POST', {'name': name}) as RecordMap;
  static Future<RecordMap> join(String code, {bool confirm = false}) async =>
      await _request(
              '/classes/join', 'POST', {'code': code, 'confirm': confirm})
          as RecordMap;
  static Future<void> mentor(String code, String? email) async {
    await _request('/classes/$code/mentor2', email == null ? 'DELETE' : 'POST',
        email == null ? null : {'email': email});
  }

  static Future<void> remove(String code, String uid) async {
    await _request(
        '/classes/$code/members/${Uri.encodeComponent(uid)}', 'DELETE');
  }

  static Future<void> send(String code, String uid, String text) async {
    await _request('/classes/$code/messages/${Uri.encodeComponent(uid)}',
        'POST', {'text': text});
  }
}
