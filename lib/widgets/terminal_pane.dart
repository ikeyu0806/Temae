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

/// A terminal with its header (branch, languages, GCP, attention) and footer
/// (how the last command ended).
class TerminalPane extends StatelessWidget {
  const TerminalPane({
    super.key,
    required this.session,
    required this.paneContext,
    required this.claudeSetup,
    this.focusNode,
  });

  final TerminalSession session;
  final PaneContext paneContext;
  final ClaudeSetup claudeSetup;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    return AttentionFrame(
      attention: session.attention,
      child: Column(
        children: [
          PaneHeader(pane: paneContext, attention: session.attention),
          Expanded(
            child: ColoredBox(
              color: pal.surface,
              child: TerminalView(
                session.terminal,
                controller: session.controller,
                focusNode: focusNode,
                autofocus: true,
                theme: pal.terminalTheme,
                textStyle: kTerminalStyle,
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 6),
                keyboardAppearance: pal.brightness,
                cursorType: TerminalCursorType.verticalBar,
                onKeyEvent: (node, event) {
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
