import 'package:flutter/services.dart';

/// The window around the app. Only the Windows build has one to control.
class WindowControl {
  static const _channel = MethodChannel('aqua/window');

  static Future<void> setFullScreen(bool on) async {
    try {
      await _channel.invokeMethod<void>('setFullScreen', on);
    } on MissingPluginException {
      // Phones, and tests, have no such window.
    }
  }
}
