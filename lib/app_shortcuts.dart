import 'package:flutter/services.dart';

import 'attention/attention_center.dart';
import 'settings/temae_settings.dart';
import 'workspace/workspaces.dart';

/// The window's keyboard shortcuts. The terminal asks here first, so these
/// work while you type in a pane.
///
/// ⌘T new workspace · ⌘W close · ⌘1–9 switch · ⌘⇧[ ⌘⇧] previous / next
/// ⌘⇧U the workspace waiting longest · ⌘＋ ⌘− ⌘0 text size · ⌘\ sidebar
class AppShortcuts {
  AppShortcuts({
    required this.workspaces,
    required this.settings,
    required this.attention,
  });

  final Workspaces workspaces;
  final TemaeSettings settings;
  final AttentionCenter attention;

  static const _digits = [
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

  /// Runs the shortcut for [event] and returns true, or returns false.
  bool handle(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    final keys = HardwareKeyboard.instance;
    if (!keys.isMetaPressed || keys.isControlPressed || keys.isAltPressed) {
      return false;
    }
    final key = event.logicalKey;
    final shift = keys.isShiftPressed;
    final repeat = event is KeyRepeatEvent;

    // Text size may repeat while held.
    if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.numpadAdd ||
        key == LogicalKeyboardKey.semicolon) {
      settings.growFont();
      return true;
    }
    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      settings.shrinkFont();
      return true;
    }
    if (repeat) return false;

    if (!shift) {
      if (key == LogicalKeyboardKey.keyT) {
        workspaces.add();
        return true;
      }
      if (key == LogicalKeyboardKey.keyW) {
        workspaces.closeSelected();
        return true;
      }
      if (key == LogicalKeyboardKey.digit0) {
        settings.resetFont();
        return true;
      }
      if (key == LogicalKeyboardKey.backslash) {
        settings.toggleSidebar();
        return true;
      }
      final digit = _digits.indexOf(key);
      if (digit >= 0) {
        workspaces.select(digit);
        return true;
      }
      return false;
    }

    if (key == LogicalKeyboardKey.bracketRight ||
        key == LogicalKeyboardKey.braceRight) {
      workspaces.next();
      return true;
    }
    if (key == LogicalKeyboardKey.bracketLeft ||
        key == LogicalKeyboardKey.braceLeft) {
      workspaces.previous();
      return true;
    }
    if (key == LogicalKeyboardKey.keyU) {
      final pane = attention.nextWaiting();
      if (pane != null) workspaces.selectId(pane.id);
      return true;
    }
    return false;
  }
}
