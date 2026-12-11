import 'package:material_ui/material_ui.dart';

import '../../../shared/session/shell_state.dart';
import '../../../shared/theme/temae_palette.dart';
import '../claude_setup.dart';

/// Offers to connect Claude Code once you have run `claude` in a pane, so
/// its permission prompts light the lantern.
class ClaudeBanner extends StatelessWidget {
  const ClaudeBanner({super.key, required this.setup, required this.shell});

  final ClaudeSetup setup;
  final ShellState shell;

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([setup, shell]),
      builder: (context, _) {
        final error = setup.error;
        if (error == null &&
            !setup.shouldOffer(shell.history.map((c) => c.command))) {
          return const SizedBox.shrink();
        }
        return Container(
          padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
          decoration: BoxDecoration(
            color: pal.accentSoft,
            border: Border(top: BorderSide(color: pal.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  error ??
                      'Claude Code と連携すると、確認待ちになったときにアイコンでお知らせします。'
                          '~/.claude/settings.json にフックを追加します（元のファイルは控えを残します）。',
                  style: TextStyle(fontSize: 11.5, color: pal.accentText),
                ),
              ),
              const SizedBox(width: 8),
              if (error == null)
                TextButton(
                  onPressed: setup.install,
                  child: Text(
                    '連携する',
                    style: TextStyle(fontSize: 12, color: pal.accentText),
                  ),
                ),
              TextButton(
                onPressed: setup.dismiss,
                child: Text(
                  error == null ? 'あとで' : '閉じる',
                  style: TextStyle(fontSize: 12, color: pal.textMuted),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
