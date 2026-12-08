import 'package:material_ui/material_ui.dart';

import 'app_shortcuts.dart';
import 'attention/attention_center.dart';
import 'attention/claude_setup.dart';
import 'settings/temae_settings.dart';
import 'shell/shell_integration.dart';
import 'theme/temae_palette.dart';
import 'theme/temae_theme.dart';
import 'widgets/sidebar.dart';
import 'widgets/terminal_pane.dart';
import 'widgets/washi.dart';
import 'workspace/workspaces.dart';

class TemaeApp extends StatelessWidget {
  const TemaeApp({
    super.key,
    required this.integration,
    required this.attention,
    required this.claudeSetup,
    required this.settings,
    this.initialFolder,
  });

  final ShellIntegration integration;
  final AttentionCenter attention;
  final ClaudeSetup claudeSetup;
  final TemaeSettings settings;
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
        settings: settings,
        initialFolder: initialFolder,
      ),
    );
  }
}

/// The window: a washi-paper room with the workspaces (席) on the left and
/// the selected workspace's terminal laid on it like a sheet of paper.
class TemaeHome extends StatefulWidget {
  const TemaeHome({
    super.key,
    required this.integration,
    required this.attention,
    required this.claudeSetup,
    required this.settings,
    this.initialFolder,
  });

  final ShellIntegration integration;
  final AttentionCenter attention;
  final ClaudeSetup claudeSetup;
  final TemaeSettings settings;
  final String? initialFolder;

  @override
  State<TemaeHome> createState() => _TemaeHomeState();
}

class _TemaeHomeState extends State<TemaeHome> {
  late final Workspaces _workspaces = Workspaces(
    integration: widget.integration,
    attention: widget.attention,
  );
  late final AppShortcuts _shortcuts = AppShortcuts(
    workspaces: _workspaces,
    settings: widget.settings,
    attention: widget.attention,
  );

  @override
  void initState() {
    super.initState();
    _workspaces.add(cwd: widget.initialFolder);
    widget.attention.bridge.onFocusPane(_workspaces.selectId);
  }

  @override
  void dispose() {
    _workspaces.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    return Scaffold(
      backgroundColor: pal.paper,
      body: Focus(
        // Shortcuts that reach here when no terminal has focus.
        onKeyEvent: (node, event) => _shortcuts.handle(event)
            ? KeyEventResult.handled
            : KeyEventResult.ignored,
        child: Washi(
          color: pal.paper,
          fiber: pal.fiber,
          child: ListenableBuilder(
            listenable: Listenable.merge([_workspaces, widget.settings]),
            builder: (context, _) {
              final sidebar = widget.settings.sidebarVisible;
              final items = _workspaces.items;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (sidebar)
                    Sidebar(workspaces: _workspaces, settings: widget.settings),
                  Expanded(
                    child: Column(
                      children: [
                        // Without the sidebar, keep room for the traffic
                        // lights and a place to drag the window.
                        WindowDragArea(
                          child: SizedBox(
                            height: sidebar ? 12 : 34,
                            width: double.infinity,
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              sidebar ? 0 : 12,
                              0,
                              12,
                              12,
                            ),
                            child: _Sheet(
                              pal: pal,
                              child: IndexedStack(
                                index: _workspaces.selectedIndex,
                                children: [
                                  for (final ws in items)
                                    TerminalPane(
                                      key: ValueKey(ws.id),
                                      session: ws.session,
                                      paneContext: ws.context,
                                      claudeSetup: widget.claudeSetup,
                                      focusNode: ws.focusNode,
                                      fontSize: widget.settings.fontSize,
                                      onShortcut: _shortcuts.handle,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The terminal's sheet: a slightly whiter paper with a hairline edge and a
/// soft shadow, laid on the room's washi.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.pal, required this.child});

  final TemaePalette pal;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: pal.ink.withValues(alpha: pal.isDark ? 0.35 : 0.07),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: pal.border),
          ),
          child: child,
        ),
      ),
    );
  }
}
