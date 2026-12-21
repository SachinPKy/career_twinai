import 'dart:js_interop';

@JS('careerAlerts.call')
external JSPromise<JSString> _call(JSString action, JSString key);
@JS('careerAlerts.listen')
external void _listen(JSFunction? callback);

Future<String> pushCall(String action, String key) async =>
    (await _call(action.toJS, key.toJS).toDart).toDart;
void listenPush(void Function(String)? callback) {
  _listen(callback == null
      ? null
      : ((JSString action) => callback(action.toDart)).toJS);
}
