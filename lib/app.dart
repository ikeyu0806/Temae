import 'package:material_ui/material_ui.dart';

import 'context/pane_context.dart';
import 'shell/shell_integration.dart';
import 'shell/terminal_session.dart';
import 'theme/temae_palette.dart';
import 'theme/temae_theme.dart';
import 'widgets/terminal_pane.dart';

class TemaeApp extends StatelessWidget {
  const TemaeApp({super.key, required this.integration, this.initialFolder});

  final ShellIntegration integration;
  final String? initialFolder;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Temae',
      debugShowCheckedModeBanner: false,
      theme: buildTemaeTheme(TemaePalette.day),
      darkTheme: buildTemaeTheme(TemaePalette.night),
      home: TemaeHome(integration: integration, initialFolder: initialFolder),
    );
  }
}

/// One window, one pane for now. Tabs and splits come next.
class TemaeHome extends StatefulWidget {
  const TemaeHome({super.key, required this.integration, this.initialFolder});

  final ShellIntegration integration;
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

  @override
  void dispose() {
    _context.dispose();
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: TerminalPane(session: _session, paneContext: _context),
    );
  }
}
