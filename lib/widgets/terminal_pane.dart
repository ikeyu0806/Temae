import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../attention/claude_setup.dart';
import '../context/pane_context.dart';
import '../shell/terminal_session.dart';
import '../theme/temae_palette.dart';
import '../theme/temae_theme.dart';
import 'attention_badge.dart';
import 'claude_banner.dart';
import 'command_footer.dart';
import 'pane_header.dart';
import 'washi.dart';

/// A terminal with its header (branch, languages, GCP, attention) and footer
/// (how the last command ended).
class TerminalPane extends StatelessWidget {
  const TerminalPane({
    super.key,
    required this.session,
    required this.paneContext,
    required this.claudeSetup,
    this.focusNode,
    this.fontSize = 13,
    this.onShortcut,
  });

  final TerminalSession session;
  final PaneContext paneContext;
  final ClaudeSetup claudeSetup;
  final FocusNode? focusNode;
  final double fontSize;

  /// The window's shortcuts get each key first (⌘T, ⌘1, ⌘＋ …).
  final bool Function(KeyEvent event)? onShortcut;

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    return AttentionFrame(
      attention: session.attention,
      child: Column(
        children: [
          WindowDragArea(
            child: PaneHeader(pane: paneContext, attention: session.attention),
          ),
          Expanded(
            child: ColoredBox(
              color: pal.surface,
              child: TerminalView(
                session.terminal,
                controller: session.controller,
                focusNode: focusNode,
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
                  // Typing in the pane means you have seen it.
                  if (event is KeyDownEvent) session.acknowledge();
                  return KeyEventResult.ignored;
                },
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
