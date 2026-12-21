import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_service.dart';
import 'opportunity_match.dart';
import 'push_native.dart' if (dart.library.js_interop) 'push_web.dart';

class AlertService {
  static void listen(void Function(String)? callback) => listenPush(callback);

  static Future<RecordMap> request(String path,
      [String method = 'GET', RecordMap? data]) async {
    final req =
        http.Request(method, Uri.parse('${ApiService.baseUrl}/alerts$path'));
    req.headers.addAll(await ApiService.authHeaders());
    if (data != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(data);
    }
    final response = await req
        .send()
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 25));
    final result = jsonDecode(utf8.decode(response.bodyBytes)) as RecordMap;
    if (response.statusCode != 200) {
      throw StateError(result['detail'] is String
          ? result['detail']
          : 'Could not update alerts. Please try again.');
    }
    return result;
  }

  static Future<RecordMap> browser(String action, [String key = '']) async =>
      jsonDecode(await pushCall(action, key)) as RecordMap;

  static Future<RecordMap> status() async {
    final state = await browser('status');
    final endpoint = state['device']?['endpoint'];
    if (endpoint != null && state['permission'] == 'granted') {
      final data = await request('/status', 'POST', {'endpoint': endpoint});
      state['topics'] = data['topics'];
    }
    return state;
  }

  static Future<void> save(String key, Set<String> topics) async {
    final state = await browser('subscribe', key);
    final device = state['device'];
    if (device == null) {
      throw StateError(switch (state['permission']) {
        'denied' =>
          'Notifications are blocked. Allow notifications in the site settings, then refresh.',
        'default' => 'Permission was dismissed. Select Enable when ready.',
        _ =>
          'Could not subscribe. Try an updated browser on HTTPS or localhost.'
      });
    }
    await request('/device', 'PUT', {
      'endpoint': device['endpoint'],
      'keys': device['keys'],
      'topics': topics.toList()
    });
  }

  static Future<void> disable() async {
    final endpoint = (await browser('status'))['device']?['endpoint'];
    try {
      if (endpoint != null)
        await request('/device', 'DELETE', {'endpoint': endpoint})
            .timeout(const Duration(seconds: 4));
    } finally {
      final result = await browser('unsubscribe');
      if (result['permission'] == 'error')
        throw StateError(
            'Turn off notifications in your browser site settings.');
    }
  }

  static Future<void> test() async {
    final device = (await browser('status'))['device'];
    if (device == null) throw StateError('Enable browser notifications first.');
    await request('/test', 'POST', {'endpoint': device['endpoint']});
  }
}
