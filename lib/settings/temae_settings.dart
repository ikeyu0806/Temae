import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// Settings you change while working: text size and the sidebar. Saved to
/// Application Support so they survive a restart.
class TemaeSettings extends ChangeNotifier {
  TemaeSettings({this.path});

  static const double defaultFontSize = 13;
  static const double minFontSize = 9;
  static const double maxFontSize = 28;

  /// Where settings are saved; null keeps them in memory (tests).
  final String? path;
  double _fontSize = defaultFontSize;
  bool _sidebarVisible = true;

  double get fontSize => _fontSize;
  bool get sidebarVisible => _sidebarVisible;

  static Future<TemaeSettings> load(String path) async {
    final settings = TemaeSettings(path: path);
    await settings._read();
    return settings;
  }

  Future<void> _read() async {
    final path = this.path;
    if (path == null) return;
    try {
      final json = jsonDecode(await File(path).readAsString());
      if (json is Map<String, dynamic>) {
        final size = json['fontSize'];
        if (size is num) _fontSize = clampFontSize(size.toDouble());
        final sidebar = json['sidebarVisible'];
        if (sidebar is bool) _sidebarVisible = sidebar;
      }
    } on Object {
      // First launch or unreadable: keep what we have.
    }
  }

  /// ⌘⇧,: reads the file again, after you edited it (⌘,).
  Future<void> reload() async {
    await _read();
    notifyListeners();
  }

  static double clampFontSize(double size) =>
      size.clamp(minFontSize, maxFontSize).roundToDouble();

  set fontSize(double size) {
    final next = clampFontSize(size);
    if (next == _fontSize) return;
    _fontSize = next;
    _changed();
  }

  void growFont() => fontSize = _fontSize + 1;
  void shrinkFont() => fontSize = _fontSize - 1;
  void resetFont() => fontSize = defaultFontSize;

  void toggleSidebar() {
    _sidebarVisible = !_sidebarVisible;
    _changed();
  }

  void _changed() {
    notifyListeners();
    save();
  }

  /// Writes the settings and returns the file's path, or null in memory.
  Future<String?> save() async {
    final path = this.path;
    if (path == null) return null;
    try {
      await File(path).parent.create(recursive: true);
      await File(path).writeAsString(
        jsonEncode({'fontSize': _fontSize, 'sidebarVisible': _sidebarVisible}),
      );
    } on FileSystemException {
      // Not fatal; the setting still applies for this run.
    }
    return path;
  }

  static String defaultPath(String root) => p.join(root, 'settings.json');
}
