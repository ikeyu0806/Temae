import 'package:material_ui/material_ui.dart';

import '../attention/attention_center.dart';
import '../context/pane_context.dart';
import '../shell/shell_integration.dart';
import '../shell/terminal_session.dart';

/// One workspace (席) in the sidebar: a shell and what we know about it.
class Workspace {
  Workspace({required this.session, required this.context})
    : focusNode = FocusNode(debugLabel: session.id);

  final TerminalSession session;
  final PaneContext context;
  final FocusNode focusNode;

  String get id => session.id;

  void dispose() {
    focusNode.dispose();
    context.dispose();
    session.dispose();
  }
}

/// The workspaces of the window, in sidebar order, and which one is shown.
class Workspaces extends ChangeNotifier {
  Workspaces({
    required this.integration,
    required this.attention,
    this.sessionFactory,
  });

  final ShellIntegration integration;
  final AttentionCenter attention;

  /// For tests: builds sessions without starting a real shell.
  final TerminalSession Function(String id, String? cwd)? sessionFactory;

  final List<Workspace> _items = [];
  int _selected = 0;
  int _nextId = 1;

  List<Workspace> get items => List.unmodifiable(_items);
  int get selectedIndex => _selected;
  Workspace? get selected => _items.isEmpty ? null : _items[_selected];

  /// Opens a new workspace after the current one, in [cwd] or in the
  /// current workspace's folder.
  Workspace add({String? cwd}) {
    final id = 'pane-${_nextId++}';
    final folder = cwd ?? selected?.session.shell.cwd;
    final session =
        sessionFactory?.call(id, folder) ??
        TerminalSession(
          id: id,
          integration: integration,
          workingDirectory: folder,
        );
    final ws = Workspace(session: session, context: PaneContext(session.shell));
    final at = _items.isEmpty ? 0 : _selected + 1;
    _items.insert(at, ws);
    attention.register(session);
    session.addListener(notifyListeners);
    session.shell.addListener(notifyListeners);
    ws.context.addListener(notifyListeners);
    _selected = at;
    notifyListeners();
    _focusSoon(ws);
    return ws;
  }

  void select(int index) {
    if (index < 0 || index >= _items.length) return;
    _selected = index;
    notifyListeners();
    _focusSoon(_items[index]);
  }

  void selectId(String id) {
    final i = _items.indexWhere((w) => w.id == id);
    if (i >= 0) select(i);
  }

  void next() => select((_selected + 1) % _items.length);
  void previous() => select((_selected - 1 + _items.length) % _items.length);

  /// Closes a workspace. The last one is replaced by a fresh one, so the
  /// window is never empty.
  void close(int index) {
    if (index < 0 || index >= _items.length) return;
    final ws = _items.removeAt(index);
    attention.unregister(ws.session);
    ws.session.removeListener(notifyListeners);
    ws.session.shell.removeListener(notifyListeners);
    ws.context.removeListener(notifyListeners);
    if (_items.isEmpty) {
      _selected = 0;
      add(cwd: ws.session.shell.cwd);
    } else {
      if (_selected >= _items.length || _selected > index) {
        _selected = (_selected - 1).clamp(0, _items.length - 1);
      }
      notifyListeners();
      _focusSoon(_items[_selected]);
    }
    // Let the widget tree drop the pane before its resources go.
    WidgetsBinding.instance.addPostFrameCallback((_) => ws.dispose());
  }

  void closeSelected() => close(_selected);

  /// Moves a workspace in the sidebar (drag to reorder).
  void move(int from, int to) {
    if (from == to || from < 0 || from >= _items.length) return;
    final selectedId = selected?.id;
    final ws = _items.removeAt(from);
    _items.insert(to.clamp(0, _items.length), ws);
    _selected = _items.indexWhere((w) => w.id == selectedId);
    notifyListeners();
  }

  void _focusSoon(Workspace ws) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_items.contains(ws)) ws.focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    for (final ws in _items) {
      attention.unregister(ws.session);
      ws.dispose();
    }
    _items.clear();
    super.dispose();
  }
}
