import 'package:flutter/services.dart';

/// macOS side of attention: system notifications and the Dock badge.
/// Implemented in macos/Runner/MainFlutterWindow.swift.
class NativeBridge {
  NativeBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('dev.ikeyu.temae/attention');

  final MethodChannel _channel;

  /// Called when you click a notification, with the pane it was about.
  void onFocusPane(void Function(String paneId) handler) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'focusPane' && call.arguments is String) {
        handler(call.arguments as String);
      }
    });
  }

  /// Posts a notification if Temae is not the active app. [sound] plays the
  /// system sound "Bottle", a soft knock like a 鹿威し.
  Future<void> notify({
    required String title,
    required String body,
    required String paneId,
    bool sound = false,
  }) => _invoke('notify', {
    'title': title,
    'body': body,
    'paneId': paneId,
    'sound': sound,
  });

  /// Sets the Dock badge; 0 clears it.
  Future<void> setBadge(int count) => _invoke('setBadge', count);

  Future<void> _invoke(String method, Object? args) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // Tests and other platforms: nothing to show.
    } on PlatformException {
      // Notifications may be turned off; the in-app lantern still shows.
    }
  }
}
