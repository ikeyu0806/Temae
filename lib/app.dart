import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'attention/attention_center.dart';
import 'attention/claude_setup.dart';
import 'context/pane_context.dart';
import 'shell/shell_integration.dart';
import 'shell/terminal_session.dart';
import 'theme/temae_palette.dart';
import 'theme/temae_theme.dart';
import 'widgets/terminal_pane.dart';

class TemaeApp extends StatelessWidget {
  const TemaeApp({
    super.key,
    required this.integration,
    required this.attention,
    required this.claudeSetup,
    this.initialFolder,
  });

  final ShellIntegration integration;
  final AttentionCenter attention;
  final ClaudeSetup claudeSetup;
  final String? initialFolder;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Temae',
      debugShowCheckedModeBanner: false,
      theme: buildTemaeTheme(TemaePalette.day),
      darkTheme: buildTemaeTheme(TemaePalette.night),
      home: TemaeHome(
        integration: integration,
        attention: attention,
        claudeSetup: claudeSetup,
        initialFolder: initialFolder,
      ),
    );
  }
}

/// One window, one pane for now. Tabs and splits come next.
class TemaeHome extends StatefulWidget {
  const TemaeHome({
    super.key,
    required this.integration,
    required this.attention,
    required this.claudeSetup,
    this.initialFolder,
  });

  final ShellIntegration integration;
  final AttentionCenter attention;
  final ClaudeSetup claudeSetup;
  final String? initialFolder;

  @override
  State<TemaeHome> createState() => _TemaeHomeState();
}

class _TemaeHomeState extends State<TemaeHome> {
  late final TerminalSession _session = TerminalSession(
    id: 'pane-1',
    integration: widget.integration,
    workingDirectory: widget.initialFolder,
  );
  late final PaneContext _context = PaneContext(_session.shell);
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.attention.register(_session);
    widget.attention.bridge.onFocusPane(_focusPane);
  }

  void _focusPane(String paneId) {
    if (paneId == _session.id) _focus.requestFocus();
  }

  /// ⌘⇧U: go to the pane that has waited longest.
  void _jumpToWaiting() {
    final pane = widget.attention.nextWaiting();
    if (pane != null) _focusPane(pane.id);
  }

  @override
  void dispose() {
    widget.attention.unregister(_session);
    _focus.dispose();
    _context.dispose();
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyU, meta: true, shift: true):
            _jumpToWaiting,
      },
      child: Scaffold(
        body: TerminalPane(
          session: _session,
          paneContext: _context,
          claudeSetup: widget.claudeSetup,
          focusNode: _focus,
        ),
      ),
    );
  }
}
