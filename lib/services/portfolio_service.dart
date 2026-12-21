import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'api_service.dart';
import 'opportunity_match.dart';

class PortfolioService {
  static Uri endpoint(String path) =>
      Uri.parse('${ApiService.baseUrl}/portfolio/$path');

  static Future<RecordMap> upload(String path, PlatformFile file,
      {Map<String, String> fields = const {}}) async {
    final bytes = file.bytes;
    if (bytes == null) throw StateError('The file could not be read.');
    final request = http.MultipartRequest('POST', endpoint(path))
      ..headers.addAll(await ApiService.authHeaders())
      ..fields.addAll(fields)
      ..files.add(
          http.MultipartFile.fromBytes('file', bytes, filename: file.name));
    final response = await http.Response.fromStream(await request
        .send()
        .timeout(Duration(seconds: path == 'resume' ? 160 : 50)));
    final data = jsonDecode(utf8.decode(response.bodyBytes)) as RecordMap;
    if (response.statusCode != 200) {
      throw StateError(data['detail'] is String
          ? data['detail']
          : 'Please check the uploaded file.');
    }
    return data;
  }

  static Future<RecordMap> resumeProfile([RecordMap? changes]) async {
    final url = endpoint('resume/profile');
    final headers = await ApiService.authHeaders();
    final response = await (changes == null
            ? http.get(url, headers: headers)
            : http.put(url,
                headers: {
                  ...headers,
                  'Content-Type': 'application/json; charset=utf-8'
                },
                body: jsonEncode(changes)))
        .timeout(const Duration(seconds: 45));
    final result = jsonDecode(utf8.decode(response.bodyBytes)) as RecordMap;
    if (response.statusCode != 200) {
      final error = result['detail'];
      if (error is List && error.isNotEmpty) {
        final first = error.first as Map;
        final fields = (first['loc'] as List).skip(1).join(' · ');
        throw StateError('Check $fields. ${first["msg"]}');
      }
      throw StateError(
          error is String ? error : 'Could not open your résumé. Try again.');
    }
    return result;
  }

  static Future<List<RecordMap>> list() async {
    final r = await http
        .get(endpoint('certificates'), headers: await ApiService.authHeaders())
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw StateError('Unable to open your library.');
    return (jsonDecode(utf8.decode(r.bodyBytes)) as List).cast<RecordMap>();
  }

  static Future<Uint8List> file(String id) async {
    final r = await http
        .get(endpoint('certificates/$id'),
            headers: await ApiService.authHeaders())
        .timeout(const Duration(seconds: 35));
    if (r.statusCode != 200) throw StateError('File unavailable.');
    return r.bodyBytes;
  }

  static Future<void> remove(String id) async {
    final r = await http
        .delete(endpoint('certificates/$id'),
            headers: await ApiService.authHeaders())
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200)
      throw StateError('Could not delete the certificate.');
  }
}
