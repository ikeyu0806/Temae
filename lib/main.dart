import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'attention/attention_center.dart';
import 'attention/attention_server.dart';
import 'attention/claude_hooks.dart';
import 'attention/claude_setup.dart';
import 'attention/native_bridge.dart';
import 'settings/temae_settings.dart';
import 'shell/shell_integration.dart';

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

  runApp(
    TemaeApp(
      integration: integration,
      attention: attention,
      claudeSetup: claudeSetup,
      settings: settings,
      initialFolder: initialFolderFromArgs(args),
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
