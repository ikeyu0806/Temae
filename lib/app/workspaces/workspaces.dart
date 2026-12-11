import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../features/attention/attention_center.dart';
import '../../features/pane_context/pane_context.dart';
import '../../features/terminal/shell_integration.dart';
import '../../features/terminal/terminal_search.dart';
import '../../features/terminal/terminal_session.dart';
import '../../shared/session/attention.dart';
import 'split_layout.dart';

/// One terminal in a tab: a shell, what we know about it, and the handles
/// its view needs (focus, scrolling, find).
class Pane {
  Pane({required this.session, required this.context})
    : focusNode = FocusNode(debugLabel: session.id),
      scroll = ScrollController(),
      find = TerminalSearch(session.terminal, session.controller),
      key = GlobalKey(debugLabel: session.id) {
    find.onReveal = (line) => revealLine(line, center: true);
  }

  final TerminalSession session;
  final PaneContext context;
  final FocusNode focusNode;
  final ScrollController scroll;
  final TerminalSearch find;

  /// Keeps the pane's view (and its state) when the split tree changes.
  final GlobalKey key;

  String get id => session.id;

  /// Height of one terminal line, from the scroll extent; null before the
  /// view is laid out or while everything fits.
  double? get _lineHeight {
    if (!scroll.hasClients) return null;
    final pos = scroll.position;
    final lines = session.terminal.buffer.height;
    if (lines <= 0 || pos.maxScrollExtent <= 0) return null;
    return (pos.maxScrollExtent + pos.viewportDimension) / lines;
  }

  /// The buffer line at the top of the view.
  int? get topLine {
    final h = _lineHeight;
    return h == null ? null : (scroll.offset / h).round();
  }

  void scrollToTop() => _jump((_) => 0);
  void scrollToBottom() => _jump((p) => p.maxScrollExtent);
  void pageUp() => _jump((p) => p.pixels - p.viewportDimension * 0.9);
  void pageDown() => _jump((p) => p.pixels + p.viewportDimension * 0.9);

  /// Puts buffer line [y] at the top of the view, or in its middle.
  void revealLine(int y, {bool center = false}) {
    final h = _lineHeight;
    if (h == null) return;
    _jump((p) => y * h - (center ? p.viewportDimension / 2 - h : 0));
  }

  /// ⌘↑ / ⌘↓: the previous or next prompt.
  void jumpToPrompt(int step) {
    final top = topLine;
    if (top == null) return;
    final lines = session.promptLines;
    if (step < 0) {
      final before = lines.where((y) => y < top);
      if (before.isNotEmpty) revealLine(before.last);
    } else {
      final after = lines.where((y) => y > top);
      if (after.isEmpty) {
        scrollToBottom();
      } else {
        revealLine(after.first);
      }
    }
  }

  /// ⌘J: show the selection.
  void scrollToSelection() {
    final sel = session.controller.selection;
    if (sel != null) revealLine(sel.normalized.begin.y, center: true);
  }

  void _jump(double Function(ScrollPosition p) to) {
    if (!scroll.hasClients) return;
    final p = scroll.position;
    p.jumpTo(to(p).clamp(0.0, p.maxScrollExtent));
  }

  void dispose() {
    find.dispose();
    scroll.dispose();
    focusNode.dispose();
    context.dispose();
    session.dispose();
  }
}

/// A tab: a seat (席) in the sidebar, whose panes share its space.
class Workspace {
  Workspace._(this.id, Pane first)
    : layout = SplitLayout(first.id),
      focusedId = first.id {
    _panes[first.id] = first;
  }

  final String id;
  SplitLayout layout;
  final Map<String, Pane> _panes = {};

  /// The pane that has (or last had) the keyboard.
  String focusedId;

  /// ⌘⇧⏎: the focused pane fills the tab.
  bool zoomed = false;

  /// A name you gave it (⌘⇧R); otherwise the focused pane's folder.
  String? customName;

  Pane get focused => _panes[focusedId] ?? panes.first;
  List<Pane> get panes => [for (final id in layout.panes) _panes[id]!];
  Pane? pane(String id) => _panes[id];
  int get length => _panes.length;

  String get name => customName ?? focused.session.displayName;

  /// The pane whose attention the sidebar shows: one waiting, else focused.
  Pane get attentionPane {
    for (final p in panes) {
      if (p.session.attention.value.kind == AttentionKind.ask) return p;
    }
    return focused;
  }
}

/// A tab or pane you closed, for ⌘⇧T.
sealed class _Closed {}

class _ClosedTab extends _Closed {
  _ClosedTab(this.index, this.json);
  final int index;
  final Map<String, Object?> json;
}

class _ClosedPane extends _Closed {
  _ClosedPane(this.tabId, this.place, this.cwd);
  final String tabId;
  final ClosedPanePlace place;
  final String? cwd;
}

/// The tabs of the window, in sidebar order, and which one is shown.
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

  static const int closedLimit = 20;

  final List<Workspace> _items = [];
  final List<_Closed> _closed = [];
  int _selected = 0;
  int _nextPane = 1;
  int _nextTab = 1;
  bool _disposed = false;

  List<Workspace> get items => List.unmodifiable(_items);
  int get selectedIndex => _selected;
  Workspace? get selected => _items.isEmpty ? null : _items[_selected];
  Pane? get focusedPane => selected?.focused;
  bool get canReopen => _closed.isNotEmpty;

  // MARK: panes

  Pane _newPane(String? cwd) {
    final id = 'pane-${_nextPane++}';
    final folder = cwd != null && Directory(cwd).existsSync() ? cwd : null;
    final session =
        sessionFactory?.call(id, folder) ??
        TerminalSession(
          id: id,
          integration: integration,
          workingDirectory: folder,
        );
    final pane = Pane(session: session, context: PaneContext(session.shell));
    attention.register(session);
    session.addListener(notifyListeners);
    session.shell.addListener(notifyListeners);
    pane.context.addListener(notifyListeners);
    pane.focusNode.addListener(() => _onPaneFocus(pane));
    return pane;
  }

  void _onPaneFocus(Pane pane) {
    if (!pane.focusNode.hasFocus) return;
    final ws = _tabOf(pane.id);
    if (ws == null || ws.focusedId == pane.id) return;
    ws.focusedId = pane.id;
    notifyListeners();
  }

  void _dropPane(Pane pane) {
    attention.unregister(pane.session);
    pane.session.removeListener(notifyListeners);
    pane.session.shell.removeListener(notifyListeners);
    pane.context.removeListener(notifyListeners);
    // Let the widget tree drop the pane before its resources go.
    WidgetsBinding.instance.addPostFrameCallback((_) => pane.dispose());
  }

  Workspace? _tabOf(String paneId) {
    for (final ws in _items) {
      if (ws.pane(paneId) != null) return ws;
    }
    return null;
  }

  // MARK: tabs

  /// Opens a new tab after the current one (or at [at]), in [cwd].
  Workspace add({String? cwd, int? at}) {
    final ws = Workspace._('tab-${_nextTab++}', _newPane(cwd));
    final index = (at ?? (_items.isEmpty ? 0 : _selected + 1)).clamp(
      0,
      _items.length,
    );
    _items.insert(index, ws);
    _selected = index;
    notifyListeners();
    _focusSoon(ws.focused);
    return ws;
  }

  /// ⌘T: a new tab in the focused pane's folder.
  Future<Workspace> newTab() async {
    final cwd = await focusedPane?.session.currentDirectory();
    return add(cwd: cwd);
  }

  void select(int index) {
    if (index < 0 || index >= _items.length) return;
    _selected = index;
    notifyListeners();
    _focusSoon(_items[index].focused);
  }

  void selectLast() => select(_items.length - 1);
  void next() => select((_selected + 1) % _items.length);
  void previous() => select((_selected - 1 + _items.length) % _items.length);

  /// Shows the tab holding pane [id] and focuses that pane (a notification
  /// was clicked, or ⌘⇧U).
  void focusPaneId(String id) {
    final i = _items.indexWhere((w) => w.pane(id) != null);
    if (i < 0) return;
    final ws = _items[i];
    ws.focusedId = id;
    if (ws.zoomed && ws.length > 1) ws.zoomed = false;
    select(i);
  }

  /// Closes a tab. The last one is replaced by a fresh one, so the window
  /// is never empty.
  void close(int index) {
    if (index < 0 || index >= _items.length) return;
    final ws = _items.removeAt(index);
    _remember(_ClosedTab(index, _tabJson(ws)));
    for (final pane in ws.panes) {
      _dropPane(pane);
    }
    if (_items.isEmpty) {
      _selected = 0;
      add(cwd: ws.focused.session.shell.cwd);
    } else {
      if (_selected >= _items.length || _selected > index) {
        _selected = (_selected - 1).clamp(0, _items.length - 1);
      }
      notifyListeners();
      _focusSoon(_items[_selected].focused);
    }
  }

  void closeSelected() => close(_selected);

  /// Moves a tab in the sidebar (drag to reorder).
  void move(int from, int to) {
    if (from == to || from < 0 || from >= _items.length) return;
    final selectedId = selected?.id;
    final ws = _items.removeAt(from);
    _items.insert(to.clamp(0, _items.length), ws);
    _selected = _items.indexWhere((w) => w.id == selectedId);
    notifyListeners();
  }

  /// ⌘⇧R: names the tab; an empty name goes back to the folder's.
  void rename(int index, String name) {
    if (index < 0 || index >= _items.length) return;
    final trimmed = name.trim();
    _items[index].customName = trimmed.isEmpty ? null : trimmed;
    notifyListeners();
  }

  // MARK: splits

  /// Splits the focused pane toward [direction]; the new pane opens in
  /// [cwd] and takes the focus.
  Pane? split(SplitDirection direction, {String? cwd}) {
    final ws = selected;
    if (ws == null) return null;
    final pane = _newPane(cwd);
    ws.layout.split(ws.focusedId, pane.id, direction);
    ws._panes[pane.id] = pane;
    ws.focusedId = pane.id;
    ws.zoomed = false;
    notifyListeners();
    _focusSoon(pane);
    return pane;
  }

  /// ⌘D / ⌘⇧D: a split in the focused pane's folder.
  Future<Pane?> newSplit(SplitDirection direction) async {
    final cwd = await focusedPane?.session.currentDirectory();
    return split(direction, cwd: cwd);
  }

  void focusPane(Pane pane) {
    final ws = _tabOf(pane.id);
    if (ws == null) return;
    ws.focusedId = pane.id;
    notifyListeners();
    _focusSoon(pane);
  }

  /// ⌘] / ⌘[: the next or previous pane in the tab.
  void cycleSplit(int step) {
    final ws = selected;
    if (ws == null || ws.length < 2) return;
    ws.zoomed = false;
    focusPane(ws.pane(ws.layout.next(ws.focusedId, step: step))!);
  }

  /// ⌘⌥ + arrow: the pane on that side.
  void focusDirection(SplitDirection direction) {
    final ws = selected;
    if (ws == null || ws.zoomed) return;
    final id = ws.layout.neighbor(ws.focusedId, direction);
    if (id != null) focusPane(ws.pane(id)!);
  }

  /// ⌘⌃ + arrow: pushes the nearest divider.
  void resize(SplitDirection direction) {
    final ws = selected;
    if (ws == null) return;
    if (ws.layout.resize(ws.focusedId, direction)) notifyListeners();
  }

  /// Dragging a divider.
  void setRatio(SplitBranch branch, double ratio) {
    branch.ratio = ratio.clamp(SplitLayout.minRatio, SplitLayout.maxRatio);
    notifyListeners();
  }

  /// ⌘⌃=: every pane the same share.
  void equalize() {
    selected?.layout.equalize();
    notifyListeners();
  }

  /// ⌘⇧⏎: the focused pane fills the tab, or the splits come back.
  void toggleZoom() {
    final ws = selected;
    if (ws == null || ws.length < 2) return;
    ws.zoomed = !ws.zoomed;
    notifyListeners();
    _focusSoon(ws.focused);
  }

  /// ⌘W: closes the focused pane; the tab goes with its last pane.
  void closePane([Pane? pane]) {
    pane ??= focusedPane;
    if (pane == null) return;
    final ws = _tabOf(pane.id);
    if (ws == null) return;
    if (ws.length == 1) {
      close(_items.indexOf(ws));
      return;
    }
    final focusNext = ws.layout.neighborOf(pane.id);
    final place = ws.layout.remove(pane.id)!;
    ws._panes.remove(pane.id);
    _remember(_ClosedPane(ws.id, place, pane.session.shell.cwd));
    if (ws.focusedId == pane.id) ws.focusedId = focusNext ?? ws.panes.first.id;
    if (ws.length < 2) ws.zoomed = false;
    _dropPane(pane);
    notifyListeners();
    if (ws == selected) _focusSoon(ws.focused);
  }

  void _remember(_Closed closed) {
    _closed.add(closed);
    if (_closed.length > closedLimit) _closed.removeAt(0);
  }

  /// ⌘⇧T: brings back the last closed pane or tab, in its folder.
  void reopenClosed() {
    if (_closed.isEmpty) return;
    switch (_closed.removeLast()) {
      case _ClosedTab(:final index, :final json):
        final ws = _tabFromJson(json);
        if (ws == null) return;
        final at = index.clamp(0, _items.length);
        _items.insert(at, ws);
        _selected = at;
        notifyListeners();
        _focusSoon(ws.focused);
      case _ClosedPane(:final tabId, :final place, :final cwd):
        final i = _items.indexWhere((w) => w.id == tabId);
        if (i < 0) {
          add(cwd: cwd);
          return;
        }
        final ws = _items[i];
        if (ws.pane(place.neighbor) != null) ws.focusedId = place.neighbor;
        _selected = i;
        split(place.direction, cwd: cwd);
    }
  }

  // MARK: saving

  Map<String, Object?> _tabJson(Workspace ws) => {
    'name': ws.customName,
    'focused': ws.layout.panes.indexOf(ws.focusedId),
    'layout': ws.layout.toJson((id) => ws.pane(id)?.session.shell.cwd),
  };

  Workspace? _tabFromJson(Map<String, Object?> json) {
    final made = <Pane>[];
    final layout = SplitLayout.fromJson(json['layout'], (cwd) {
      final pane = _newPane(cwd is String ? cwd : null);
      made.add(pane);
      return pane.id;
    });
    if (layout == null || made.isEmpty) {
      for (final p in made) {
        _dropPane(p);
      }
      return null;
    }
    final ws = Workspace._('tab-${_nextTab++}', made.first)..layout = layout;
    for (final p in made) {
      ws._panes[p.id] = p;
    }
    final focused = json['focused'];
    final order = layout.panes;
    if (focused is int && focused >= 0 && focused < order.length) {
      ws.focusedId = order[focused];
    }
    final name = json['name'];
    if (name is String && name.isNotEmpty) ws.customName = name;
    return ws;
  }

  /// The tabs, their splits and folders, to open the same way next time.
  Map<String, Object?> toJson() => {
    'version': 1,
    'selected': _selected,
    'tabs': [for (final ws in _items) _tabJson(ws)],
  };

  /// Opens the tabs saved by [toJson]. Returns false if there were none.
  bool restore(Object? json) {
    if (json is! Map) return false;
    final tabs = json['tabs'];
    if (tabs is! List) return false;
    for (final t in tabs) {
      if (t is! Map) continue;
      final ws = _tabFromJson(t.cast<String, Object?>());
      if (ws != null) _items.add(ws);
    }
    if (_items.isEmpty) return false;
    final sel = json['selected'];
    _selected = sel is int ? sel.clamp(0, _items.length - 1) : 0;
    notifyListeners();
    _focusSoon(_items[_selected].focused);
    return true;
  }

  void _focusSoon(Pane pane) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed) return;
      if (_tabOf(pane.id) != null) pane.focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    for (final ws in _items) {
      for (final pane in ws.panes) {
        attention.unregister(pane.session);
        pane.dispose();
      }
    }
    _items.clear();
    super.dispose();
  }
}
