import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// The macOS window: full screen, closing it, and opening another one.
/// Implemented in macos/Runner/MainFlutterWindow.swift.
class WindowControl {
  WindowControl({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('dev.ikeyu.temae/window');

  final MethodChannel _channel;

  Future<void> toggleFullScreen() => _invoke('toggleFullScreen');

  /// ⌘⇧W. The app quits with its only window.
  Future<void> close() => _invoke('close');

  /// ⌘N: another Temae, its first shell in [cwd]. Each window is its own
  /// app instance, the way `open -n` starts one.
  Future<void> newWindow(String? cwd) async {
    final bundle = appBundle(Platform.resolvedExecutable);
    if (bundle == null) return;
    try {
      await Process.start('/usr/bin/open', [
        '-n',
        bundle,
        if (cwd != null) ...['--args', cwd],
      ], mode: ProcessStartMode.detached);
    } on ProcessException {
      // Could not launch; nothing else to do.
    }
  }

  /// `/A/Temae.app/Contents/MacOS/Temae` → `/A/Temae.app`.
  static String? appBundle(String executable) {
    final bundle = p.dirname(p.dirname(p.dirname(executable)));
    return bundle.endsWith('.app') ? bundle : null;
  }

  Future<void> _invoke(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on MissingPluginException {
      // Not on macOS (tests).
    } on PlatformException {
      // The window refused; nothing to do.
    }
  }
}
