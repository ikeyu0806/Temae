import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/settings/temae_settings.dart';
import 'app/workspaces/layout_store.dart';
import 'features/attention/attention_center.dart';
import 'features/attention/attention_server.dart';
import 'features/attention/claude_hooks.dart';
import 'features/attention/claude_setup.dart';
import 'features/attention/native_bridge.dart';
import 'features/terminal/shell_integration.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final integration = ShellIntegration()..install();

  final server = AttentionServer(integration.socketPath);
  try {
    await server.start();
  } on SocketException catch (e) {
    // Without the socket, OSC notifications and bells still light the lantern.
    stderr.writeln('temae: could not listen on ${integration.socketPath}: $e');
  }
  final attention = AttentionCenter(
    bridge: NativeBridge(),
    events: server.events,
  );
  final claudeSetup = ClaudeSetup(ClaudeHooks(cliPath: integration.cliPath));
  final settings = await TemaeSettings.load(
    TemaeSettings.defaultPath(integration.root),
  );

  final initialFolder = initialFolderFromArgs(args);
  runApp(
    TemaeApp(
      integration: integration,
      attention: attention,
      claudeSetup: claudeSetup,
      settings: settings,
      initialFolder: initialFolder,
      // Only a window opened plainly keeps the tabs for next time; one
      // opened on a folder (or with ⌘N) is a side window.
      layoutStore: initialFolder == null
          ? LayoutStore(LayoutStore.defaultPath(integration.root))
          : null,
    ),
  );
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
