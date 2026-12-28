import 'dart:js_interop';

@JS('khayaalListen')
external JSPromise<JSString> _listen();
@JS('khayaalCancel')
external void cancelVoice();

Future<String?> listenOnce() async => (await _listen().toDart).toDart;
