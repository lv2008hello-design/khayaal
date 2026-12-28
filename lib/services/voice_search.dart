import 'package:flutter/services.dart';

const _voice = MethodChannel('khayaal/voice');
Future<String?> listenOnce() => _voice.invokeMethod<String>('listen');
void cancelVoice() {}
