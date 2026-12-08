import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../context/pane_context.dart';
import '../shell/terminal_session.dart';
import '../theme/temae_palette.dart';
import '../theme/temae_theme.dart';
import 'command_footer.dart';
import 'pane_header.dart';

/// A terminal with its header (branch, languages, GCP) and footer (how the
/// last command ended).
class TerminalPane extends StatelessWidget {
  const TerminalPane({
    super.key,
    required this.session,
    required this.paneContext,
    this.focusNode,
  });

  final TerminalSession session;
  final PaneContext paneContext;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    return Column(children: [
      PaneHeader(pane: paneContext),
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
          ),
        ),
      ),
      CommandFooter(shell: session.shell),
    ]);
  }
}
