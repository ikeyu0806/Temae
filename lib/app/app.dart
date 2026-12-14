import 'package:material_ui/material_ui.dart';

import '../features/attention/attention_center.dart';
import '../features/attention/claude_setup.dart';
import '../features/terminal/shell_integration.dart';
import '../shared/theme/temae_palette.dart';
import '../shared/theme/temae_theme.dart';
import '../shared/widgets/washi.dart';
import 'commands/app_shortcuts.dart';
import 'commands/command_palette.dart';
import 'platform/window_control.dart';
import 'settings/temae_settings.dart';
import 'workspaces/layout_store.dart';
import 'workspaces/widgets/sidebar.dart';
import 'workspaces/widgets/split_view.dart';
import 'workspaces/widgets/terminal_pane.dart';
import 'workspaces/workspaces.dart';

class TemaeApp extends StatelessWidget {
  const TemaeApp({
    super.key,
    required this.integration,
    required this.attention,
    required this.claudeSetup,
    required this.settings,
    this.initialFolder,
    this.layoutStore,
  });

  final ShellIntegration integration;
  final AttentionCenter attention;
  final ClaudeSetup claudeSetup;
  final TemaeSettings settings;
  final String? initialFolder;

  /// Where the tabs and splits are saved; null to neither restore nor save
  /// (a window opened on a folder, or with ⌘N).
  final LayoutStore? layoutStore;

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
        layoutStore: layoutStore,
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
    this.layoutStore,
  });

  final ShellIntegration integration;
  final AttentionCenter attention;
  final ClaudeSetup claudeSetup;
  final TemaeSettings settings;
  final String? initialFolder;
  final LayoutStore? layoutStore;

  @override
  State<TemaeHome> createState() => _TemaeHomeState();
}

class _TemaeHomeState extends State<TemaeHome> {
  late final Workspaces _workspaces = Workspaces(
    integration: widget.integration,
    attention: widget.attention,
  );
  late final AppShortcuts _shortcuts =
      AppShortcuts(
          workspaces: _workspaces,
          settings: widget.settings,
          attention: widget.attention,
          window: WindowControl(),
        )
        ..onCommandPalette = _openPalette
        ..onRename = () => _rename(_workspaces.selectedIndex);

  @override
  void initState() {
    super.initState();
    widget.attention.bridge.onFocusPane(_workspaces.focusPaneId);
    _open();
  }

  Future<void> _open() async {
    final store = widget.layoutStore;
    if (store != null && widget.initialFolder == null) {
      final saved = await store.load();
      if (!mounted) return;
      if (!_workspaces.restore(saved)) _workspaces.add();
    } else {
      _workspaces.add(cwd: widget.initialFolder);
    }
    if (store != null) {
      _workspaces.addListener(() => store.scheduleSave(_workspaces));
    }
  }

  Future<void> _rename(int index) async {
    final items = _workspaces.items;
    if (index < 0 || index >= items.length) return;
    final ws = items[index];
    final name = await showRenameDialog(context, ws.customName ?? ws.name);
    if (name != null) _workspaces.rename(index, name);
    final pane = _workspaces.focusedPane;
    if (pane != null) _workspaces.focusPane(pane);
  }

  Future<void> _openPalette() async {
    final items = _workspaces.items;
    await showCommandPalette(context, [
      for (final command in TemaeCommand.values)
        if (command != TemaeCommand.commandPalette)
          PaletteItem(
            label: command.label,
            keys: command.keys,
            run: () => _shortcuts.run(command),
          ),
      for (var i = 0; i < items.length; i++)
        PaletteItem(
          group: 'タブ',
          label: items[i].name,
          keys: i < 8 ? '⌘${i + 1}' : '',
          run: () => _workspaces.select(i),
        ),
    ]);
  }

  @override
  void dispose() {
    final store = widget.layoutStore;
    if (store != null) {
      store.dispose();
      store.save(_workspaces);
    }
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
                    Sidebar(
                      workspaces: _workspaces,
                      settings: widget.settings,
                      onRename: _rename,
                    ),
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
                              child: items.isEmpty
                                  ? const SizedBox.expand()
                                  : IndexedStack(
                                      index: _workspaces.selectedIndex,
                                      children: [
                                        for (final ws in items)
                                          SplitView(
                                            key: ValueKey(ws.id),
                                            workspace: ws,
                                            workspaces: _workspaces,
                                            paneBuilder: (context, pane) =>
                                                TerminalPane(
                                                  key: pane.key,
                                                  pane: pane,
                                                  claudeSetup:
                                                      widget.claudeSetup,
                                                  fontSize:
                                                      widget.settings.fontSize,
                                                  onShortcut: _shortcuts.handle,
                                                  onClose: () => _workspaces
                                                      .closePane(pane),
                                                  dimmed:
                                                      ws.length > 1 &&
                                                      !ws.zoomed &&
                                                      ws.focusedId != pane.id,
                                                ),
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
