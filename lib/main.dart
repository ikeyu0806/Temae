import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'shell/shell_integration.dart';

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  final integration = ShellIntegration()..install();
  runApp(TemaeApp(
    integration: integration,
    initialFolder: initialFolderFromArgs(args),
  ));
}

/// Returns the first launch argument that names an existing directory.
/// macOS may add its own flags, so anything else is ignored.
String? initialFolderFromArgs(List<String> args) {
  for (final arg in args) {
    if (arg.startsWith('-')) continue;
    if (Directory(arg).existsSync()) return Directory(arg).absolute.path;
  }
  return null;
}
