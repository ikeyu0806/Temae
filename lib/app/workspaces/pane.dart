import 'package:material_ui/material_ui.dart';

import '../../features/pane_context/pane_context.dart';
import '../../features/terminal/terminal_search.dart';
import '../../features/terminal/terminal_session.dart';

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
