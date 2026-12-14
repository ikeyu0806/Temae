import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../../../features/attention/claude_setup.dart';
import '../../../features/attention/widgets/attention_badge.dart';
import '../../../features/attention/widgets/claude_banner.dart';
import '../../../features/terminal/widgets/command_footer.dart';
import '../../../features/terminal/widgets/find_bar.dart';
import '../../../shared/theme/temae_palette.dart';
import '../../../shared/theme/temae_theme.dart';
import '../../../shared/widgets/washi.dart';
import '../workspaces.dart';
import 'pane_header.dart';

/// A terminal with its header (branch, languages, GCP, attention) and footer
/// (how the last command ended).
class TerminalPane extends StatelessWidget {
  const TerminalPane({
    super.key,
    required this.pane,
    required this.claudeSetup,
    this.fontSize = 13,
    this.onShortcut,
    this.onClose,
    this.dimmed = false,
  });

  final Pane pane;
  final ClaudeSetup claudeSetup;
  final double fontSize;

  /// The window's shortcuts get each key first (⌘T, ⌘1, ⌘＋ …).
  final bool Function(KeyEvent event)? onShortcut;

  /// The header's × button: closes this pane (⌘W).
  final VoidCallback? onClose;

  /// A split that does not have the keyboard is a little faded, like
  /// Ghostty's unfocused splits.
  final bool dimmed;

  /// Keys a Mac terminal sends as line editing, as Ghostty does:
  /// ⌘← / ⌘→ start and end of line, ⌘⌫ delete to start, ⌥← / ⌥→ by word.
  static String? _editingText(KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    final meta = keys.isMetaPressed;
    final alt = keys.isAltPressed;
    if (keys.isControlPressed || keys.isShiftPressed || meta == alt) {
      return null;
    }
    final key = event.logicalKey;
    if (meta) {
      if (key == LogicalKeyboardKey.arrowLeft) return '\x01';
      if (key == LogicalKeyboardKey.arrowRight) return '\x05';
      if (key == LogicalKeyboardKey.backspace) return '\x15';
    } else {
      if (key == LogicalKeyboardKey.arrowLeft) return '\x1bb';
      if (key == LogicalKeyboardKey.arrowRight) return '\x1bf';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    final session = pane.session;
    return AttentionFrame(
      attention: session.attention,
      child: Column(
        children: [
          WindowDragArea(
            child: PaneHeader(
              pane: pane.context,
              attention: session.attention,
              onClose: onClose,
            ),
          ),
          Expanded(
            child: ColoredBox(
              color: pal.surface,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: TerminalView(
                      session.terminal,
                      controller: session.controller,
                      scrollController: pane.scroll,
                      focusNode: pane.focusNode,
                      autofocus: false,
                      theme: pal.terminalTheme,
                      textStyle: terminalStyle(fontSize),
                      padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
                      keyboardAppearance: pal.brightness,
                      cursorType: TerminalCursorType.verticalBar,
                      onKeyEvent: (node, event) {
                        if (onShortcut?.call(event) ?? false) {
                          return KeyEventResult.handled;
                        }
                        if (event is KeyUpEvent) return KeyEventResult.ignored;
                        // Typing in the pane means you have seen it.
                        session.acknowledge();
                        final text = _editingText(event);
                        if (text != null) {
                          pane.scrollToBottom();
                          session.send(text);
                          return KeyEventResult.handled;
                        }
                        return KeyEventResult.ignored;
                      },
                    ),
                  ),
                  if (dimmed)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ColoredBox(
                          color: pal.paper.withValues(
                            alpha: pal.isDark ? 0.28 : 0.32,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 8,
                    right: 12,
                    child: FindBar(
                      search: pane.find,
                      onDone: () => pane.focusNode.requestFocus(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ClaudeBanner(setup: claudeSetup, shell: session.shell),
          CommandFooter(shell: session.shell),
        ],
      ),
    );
  }
}
