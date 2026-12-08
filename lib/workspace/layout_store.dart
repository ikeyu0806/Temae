import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'workspaces.dart';

/// Saves the window's tabs and splits (with each pane's folder) so the
/// next launch opens the same way.
class LayoutStore {
  LayoutStore(this.path);

  final String path;
  Timer? _timer;
  String? _last;

  static String defaultPath(String root) => p.join(root, 'layout.json');

  /// The saved layout, or null on first launch.
  Future<Object?> load() async {
    try {
      final text = await File(path).readAsString();
      _last = text;
      return jsonDecode(text);
    } on Object {
      return null;
    }
  }

  /// Saves [workspaces] shortly, once changes settle.
  void scheduleSave(Workspaces workspaces) {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 600), () => save(workspaces));
  }

  Future<void> save(Workspaces workspaces) async {
    final text = const JsonEncoder.withIndent('  ')
        .convert(workspaces.toJson());
    if (text == _last) return;
    _last = text;
    try {
      await File(path).parent.create(recursive: true);
      await File(path).writeAsString(text);
    } on FileSystemException {
      // Not fatal: the window still works, it just won't come back.
    }
  }

  void dispose() => _timer?.cancel();
}
