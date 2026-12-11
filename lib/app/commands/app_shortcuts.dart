import 'dart:io';

import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import '../../features/attention/attention_center.dart';
import '../platform/window_control.dart';
import '../settings/temae_settings.dart';
import '../workspaces/split_layout.dart';
import '../workspaces/workspaces.dart';

/// Everything you can ask the window to do, by key or from the command
/// palette (⌘⇧P). The keys follow Ghostty's defaults, with cmux's extras.
enum TemaeCommand {
  newTab('タブを追加', '⌘T'),
  newWindow('新しいウィンドウ', '⌘N'),
  closeSurface('ペインを閉じる', '⌘W'),
  closeTab('タブを閉じる', '⌘⌥W'),
  closeWindow('ウィンドウを閉じる', '⌘⇧W'),
  reopenClosed('閉じたペイン・タブを開き直す', '⌘⇧T'),
  renameTab('タブの名前を変更', '⌘⇧R'),
  nextTab('次のタブ', '⌃Tab  ⌘⇧]'),
  previousTab('前のタブ', '⌃⇧Tab  ⌘⇧['),
  lastTab('最後のタブ', '⌘9'),
  nextWaiting('いちばん長く待っているタブへ', '⌘⇧U'),
  splitRight('右に分割', '⌘D'),
  splitDown('下に分割', '⌘⇧D'),
  splitLeft('左に分割', ''),
  splitUp('上に分割', ''),
  nextSplit('次のペイン', '⌘]'),
  previousSplit('前のペイン', '⌘['),
  focusLeft('左のペインへ', '⌘⌥←'),
  focusRight('右のペインへ', '⌘⌥→'),
  focusUp('上のペインへ', '⌘⌥↑'),
  focusDown('下のペインへ', '⌘⌥↓'),
  resizeLeft('境目を左へ', '⌘⌃←'),
  resizeRight('境目を右へ', '⌘⌃→'),
  resizeUp('境目を上へ', '⌘⌃↑'),
  resizeDown('境目を下へ', '⌘⌃↓'),
  equalizeSplits('分割を均等に', '⌘⌃='),
  toggleZoom('ペインを最大化 / 戻す', '⌘⇧⏎'),
  toggleFullscreen('フルスクリーン', '⌘⌃F  ⌘⏎'),
  toggleSidebar('サイドバーの表示・非表示', '⌘B  ⌘\\'),
  commandPalette('コマンドパレット', '⌘⇧P'),
  find('検索', '⌘F'),
  findSelection('選択した文字で検索', '⌘E'),
  findNext('次を検索', '⌘G'),
  findPrevious('前を検索', '⌘⇧G'),
  endFind('検索を閉じる', '⌘⇧F  esc'),
  copy('コピー', '⌘C'),
  paste('貼り付け', '⌘V'),
  selectAll('すべて選択', '⌘A'),
  clearScreen('画面とスクロールバックを消す', '⌘K'),
  scrollToTop('いちばん上へ', '⌘Home'),
  scrollToBottom('いちばん下へ', '⌘End'),
  pageUp('1 ページ上へ', '⌘PgUp'),
  pageDown('1 ページ下へ', '⌘PgDn'),
  previousPrompt('前のプロンプトへ', '⌘↑  ⌘⇧↑'),
  nextPrompt('次のプロンプトへ', '⌘↓  ⌘⇧↓'),
  scrollToSelection('選択範囲へスクロール', '⌘J'),
  fontGrow('文字を大きく', '⌘＋'),
  fontShrink('文字を小さく', '⌘−'),
  fontReset('文字を標準の大きさに', '⌘0'),
  openSettings('設定ファイルを開く', '⌘,'),
  reloadSettings('設定を読み直す', '⌘⇧,');

  const TemaeCommand(this.label, this.keys);

  /// What the palette shows.
  final String label;

  /// The keys, as the palette and README write them.
  final String keys;

  /// Commands that run again while the key is held.
  bool get repeats => const {
    fontGrow,
    fontShrink,
    resizeLeft,
    resizeRight,
    resizeUp,
    resizeDown,
    pageUp,
    pageDown,
    previousPrompt,
    nextPrompt,
    findNext,
    findPrevious,
    nextTab,
    previousTab,
    nextSplit,
    previousSplit,
  }.contains(this);
}

/// A key with exactly these modifiers.
class Keybind {
  const Keybind(
    this.key, {
    this.meta = false,
    this.shift = false,
    this.ctrl = false,
    this.alt = false,
  });

  final LogicalKeyboardKey key;
  final bool meta;
  final bool shift;
  final bool ctrl;
  final bool alt;

  bool matches(
    LogicalKeyboardKey pressed, {
    required bool meta,
    required bool shift,
    required bool ctrl,
    required bool alt,
  }) =>
      pressed == key &&
      meta == this.meta &&
      shift == this.shift &&
      ctrl == this.ctrl &&
      alt == this.alt;
}

typedef _K = LogicalKeyboardKey;

/// The keymap. ⌘C / ⌘V / ⌘A are left to the terminal view, which handles
/// them itself.
final Map<TemaeCommand, List<Keybind>> keymap = {
  TemaeCommand.newTab: const [Keybind(_K.keyT, meta: true)],
  TemaeCommand.newWindow: const [Keybind(_K.keyN, meta: true)],
  TemaeCommand.closeSurface: const [Keybind(_K.keyW, meta: true)],
  TemaeCommand.closeTab: const [Keybind(_K.keyW, meta: true, alt: true)],
  TemaeCommand.closeWindow: const [Keybind(_K.keyW, meta: true, shift: true)],
  TemaeCommand.reopenClosed: const [Keybind(_K.keyT, meta: true, shift: true)],
  TemaeCommand.renameTab: const [Keybind(_K.keyR, meta: true, shift: true)],
  TemaeCommand.nextTab: const [
    Keybind(_K.tab, ctrl: true),
    Keybind(_K.bracketRight, meta: true, shift: true),
    Keybind(_K.braceRight, meta: true, shift: true),
  ],
  TemaeCommand.previousTab: const [
    Keybind(_K.tab, ctrl: true, shift: true),
    Keybind(_K.bracketLeft, meta: true, shift: true),
    Keybind(_K.braceLeft, meta: true, shift: true),
  ],
  TemaeCommand.lastTab: const [Keybind(_K.digit9, meta: true)],
  TemaeCommand.nextWaiting: const [Keybind(_K.keyU, meta: true, shift: true)],
  TemaeCommand.splitRight: const [Keybind(_K.keyD, meta: true)],
  TemaeCommand.splitDown: const [Keybind(_K.keyD, meta: true, shift: true)],
  TemaeCommand.nextSplit: const [Keybind(_K.bracketRight, meta: true)],
  TemaeCommand.previousSplit: const [Keybind(_K.bracketLeft, meta: true)],
  TemaeCommand.focusLeft: const [Keybind(_K.arrowLeft, meta: true, alt: true)],
  TemaeCommand.focusRight: const [
    Keybind(_K.arrowRight, meta: true, alt: true),
  ],
  TemaeCommand.focusUp: const [Keybind(_K.arrowUp, meta: true, alt: true)],
  TemaeCommand.focusDown: const [Keybind(_K.arrowDown, meta: true, alt: true)],
  TemaeCommand.resizeLeft: const [
    Keybind(_K.arrowLeft, meta: true, ctrl: true),
  ],
  TemaeCommand.resizeRight: const [
    Keybind(_K.arrowRight, meta: true, ctrl: true),
  ],
  TemaeCommand.resizeUp: const [Keybind(_K.arrowUp, meta: true, ctrl: true)],
  TemaeCommand.resizeDown: const [
    Keybind(_K.arrowDown, meta: true, ctrl: true),
  ],
  TemaeCommand.equalizeSplits: const [
    Keybind(_K.equal, meta: true, ctrl: true),
  ],
  TemaeCommand.toggleZoom: const [
    Keybind(_K.enter, meta: true, shift: true),
    Keybind(_K.numpadEnter, meta: true, shift: true),
  ],
  TemaeCommand.toggleFullscreen: const [
    Keybind(_K.keyF, meta: true, ctrl: true),
    Keybind(_K.enter, meta: true),
    Keybind(_K.numpadEnter, meta: true),
  ],
  TemaeCommand.toggleSidebar: const [
    Keybind(_K.keyB, meta: true),
    Keybind(_K.backslash, meta: true),
  ],
  TemaeCommand.commandPalette: const [
    Keybind(_K.keyP, meta: true, shift: true),
  ],
  TemaeCommand.find: const [Keybind(_K.keyF, meta: true)],
  TemaeCommand.findSelection: const [Keybind(_K.keyE, meta: true)],
  TemaeCommand.findNext: const [Keybind(_K.keyG, meta: true)],
  TemaeCommand.findPrevious: const [Keybind(_K.keyG, meta: true, shift: true)],
  TemaeCommand.endFind: const [Keybind(_K.keyF, meta: true, shift: true)],
  TemaeCommand.clearScreen: const [Keybind(_K.keyK, meta: true)],
  TemaeCommand.scrollToTop: const [Keybind(_K.home, meta: true)],
  TemaeCommand.scrollToBottom: const [Keybind(_K.end, meta: true)],
  TemaeCommand.pageUp: const [Keybind(_K.pageUp, meta: true)],
  TemaeCommand.pageDown: const [Keybind(_K.pageDown, meta: true)],
  TemaeCommand.previousPrompt: const [
    Keybind(_K.arrowUp, meta: true),
    Keybind(_K.arrowUp, meta: true, shift: true),
  ],
  TemaeCommand.nextPrompt: const [
    Keybind(_K.arrowDown, meta: true),
    Keybind(_K.arrowDown, meta: true, shift: true),
  ],
  TemaeCommand.scrollToSelection: const [Keybind(_K.keyJ, meta: true)],
  TemaeCommand.fontGrow: const [
    Keybind(_K.equal, meta: true),
    Keybind(_K.equal, meta: true, shift: true),
    Keybind(_K.add, meta: true),
    Keybind(_K.add, meta: true, shift: true),
    Keybind(_K.numpadAdd, meta: true),
    // JIS keyboards: ＋ is ⇧; (and ⌘; reads as "bigger" there).
    Keybind(_K.semicolon, meta: true),
    Keybind(_K.semicolon, meta: true, shift: true),
  ],
  TemaeCommand.fontShrink: const [
    Keybind(_K.minus, meta: true),
    Keybind(_K.numpadSubtract, meta: true),
  ],
  TemaeCommand.fontReset: const [Keybind(_K.digit0, meta: true)],
  TemaeCommand.openSettings: const [Keybind(_K.comma, meta: true)],
  TemaeCommand.reloadSettings: const [
    Keybind(_K.comma, meta: true, shift: true),
  ],
};

const _digits = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
  LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
];

/// Finds the command for a key with these modifiers.
TemaeCommand? commandFor(
  LogicalKeyboardKey key, {
  required bool meta,
  required bool shift,
  required bool ctrl,
  required bool alt,
}) {
  for (final MapEntry(key: command, value: binds) in keymap.entries) {
    for (final b in binds) {
      if (b.matches(key, meta: meta, shift: shift, ctrl: ctrl, alt: alt)) {
        return command;
      }
    }
  }
  return null;
}

/// The window's keyboard shortcuts. The terminal asks here first, so these
/// work while you type in a pane.
class AppShortcuts {
  AppShortcuts({
    required this.workspaces,
    required this.settings,
    required this.attention,
    required this.window,
    this.onCommandPalette,
    this.onRename,
  });

  final Workspaces workspaces;
  final TemaeSettings settings;
  final AttentionCenter attention;
  final WindowControl window;

  /// Opens the command palette (it needs the widget tree).
  void Function()? onCommandPalette;

  /// Asks for the selected tab's new name.
  void Function()? onRename;

  /// Runs the shortcut for [event] and returns true, or returns false.
  bool handle(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    final keys = HardwareKeyboard.instance;
    final meta = keys.isMetaPressed;
    final shift = keys.isShiftPressed;
    final ctrl = keys.isControlPressed;
    final alt = keys.isAltPressed;
    final key = event.logicalKey;
    final repeat = event is KeyRepeatEvent;

    // ⌘1–8 (Ghostty) and ⌃1–9 (cmux): go to tab N.
    final digit = _digits.indexOf(key);
    if (digit >= 0 && !shift && !alt && meta != ctrl) {
      if (repeat) return true;
      if (meta && digit == 8) {
        workspaces.selectLast();
      } else {
        workspaces.select(digit);
      }
      return true;
    }

    final command = commandFor(
      key,
      meta: meta,
      shift: shift,
      ctrl: ctrl,
      alt: alt,
    );
    if (command == null) return false;
    if (repeat && !command.repeats) return true;
    run(command);
    return true;
  }

  /// Does [command] (from a key or the palette).
  void run(TemaeCommand command) {
    final pane = workspaces.focusedPane;
    switch (command) {
      case TemaeCommand.newTab:
        workspaces.newTab();
      case TemaeCommand.newWindow:
        _newWindow();
      case TemaeCommand.closeSurface:
        workspaces.closePane();
      case TemaeCommand.closeTab:
        workspaces.closeSelected();
      case TemaeCommand.closeWindow:
        window.close();
      case TemaeCommand.reopenClosed:
        workspaces.reopenClosed();
      case TemaeCommand.renameTab:
        onRename?.call();
      case TemaeCommand.nextTab:
        workspaces.next();
      case TemaeCommand.previousTab:
        workspaces.previous();
      case TemaeCommand.lastTab:
        workspaces.selectLast();
      case TemaeCommand.nextWaiting:
        final waiting = attention.nextWaiting();
        if (waiting != null) workspaces.focusPaneId(waiting.id);
      case TemaeCommand.splitRight:
        workspaces.newSplit(SplitDirection.right);
      case TemaeCommand.splitDown:
        workspaces.newSplit(SplitDirection.down);
      case TemaeCommand.splitLeft:
        workspaces.newSplit(SplitDirection.left);
      case TemaeCommand.splitUp:
        workspaces.newSplit(SplitDirection.up);
      case TemaeCommand.nextSplit:
        workspaces.cycleSplit(1);
      case TemaeCommand.previousSplit:
        workspaces.cycleSplit(-1);
      case TemaeCommand.focusLeft:
        workspaces.focusDirection(SplitDirection.left);
      case TemaeCommand.focusRight:
        workspaces.focusDirection(SplitDirection.right);
      case TemaeCommand.focusUp:
        workspaces.focusDirection(SplitDirection.up);
      case TemaeCommand.focusDown:
        workspaces.focusDirection(SplitDirection.down);
      case TemaeCommand.resizeLeft:
        workspaces.resize(SplitDirection.left);
      case TemaeCommand.resizeRight:
        workspaces.resize(SplitDirection.right);
      case TemaeCommand.resizeUp:
        workspaces.resize(SplitDirection.up);
      case TemaeCommand.resizeDown:
        workspaces.resize(SplitDirection.down);
      case TemaeCommand.equalizeSplits:
        workspaces.equalize();
      case TemaeCommand.toggleZoom:
        workspaces.toggleZoom();
      case TemaeCommand.toggleFullscreen:
        window.toggleFullScreen();
      case TemaeCommand.toggleSidebar:
        settings.toggleSidebar();
      case TemaeCommand.commandPalette:
        onCommandPalette?.call();
      case TemaeCommand.find:
        pane?.find.open();
      case TemaeCommand.findSelection:
        if (pane == null) break;
        final sel = pane.session.controller.selection;
        final text = sel == null
            ? null
            : pane.session.terminal.buffer.getText(sel).trim();
        pane.find.open(query: text);
      case TemaeCommand.findNext:
        if (pane == null) break;
        if (!pane.find.isOpen) pane.find.open();
        pane.find.next();
      case TemaeCommand.findPrevious:
        if (pane == null) break;
        if (!pane.find.isOpen) pane.find.open();
        pane.find.previous();
      case TemaeCommand.endFind:
        pane?.find.close();
        if (pane != null) workspaces.focusPane(pane);
      case TemaeCommand.copy:
        _copy(pane);
      case TemaeCommand.paste:
        _paste(pane);
      case TemaeCommand.selectAll:
        _selectAll(pane);
      case TemaeCommand.clearScreen:
        pane?.session.clear();
        pane?.scrollToBottom();
      case TemaeCommand.scrollToTop:
        pane?.scrollToTop();
      case TemaeCommand.scrollToBottom:
        pane?.scrollToBottom();
      case TemaeCommand.pageUp:
        pane?.pageUp();
      case TemaeCommand.pageDown:
        pane?.pageDown();
      case TemaeCommand.previousPrompt:
        pane?.jumpToPrompt(-1);
      case TemaeCommand.nextPrompt:
        pane?.jumpToPrompt(1);
      case TemaeCommand.scrollToSelection:
        pane?.scrollToSelection();
      case TemaeCommand.fontGrow:
        settings.growFont();
      case TemaeCommand.fontShrink:
        settings.shrinkFont();
      case TemaeCommand.fontReset:
        settings.resetFont();
      case TemaeCommand.openSettings:
        _openSettings();
      case TemaeCommand.reloadSettings:
        settings.reload();
    }
  }

  Future<void> _newWindow() async {
    final cwd = await workspaces.focusedPane?.session.currentDirectory();
    await window.newWindow(cwd);
  }

  Future<void> _openSettings() async {
    final path = await settings.save();
    if (path == null) return;
    try {
      await Process.run('/usr/bin/open', ['-t', path]);
    } on ProcessException {
      // Nothing to open it with.
    }
  }

  static Future<void> _copy(Pane? pane) async {
    final sel = pane?.session.controller.selection;
    if (pane == null || sel == null) return;
    final text = pane.session.terminal.buffer.getText(sel);
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
  }

  static Future<void> _paste(Pane? pane) async {
    if (pane == null) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text != null && text.isNotEmpty) pane.session.terminal.paste(text);
  }

  static void _selectAll(Pane? pane) {
    if (pane == null) return;
    final buffer = pane.session.terminal.buffer;
    pane.session.controller.setSelection(
      buffer.createAnchor(0, 0),
      buffer.createAnchor(buffer.viewWidth, buffer.height - 1),
      mode: SelectionMode.line,
    );
  }
}
