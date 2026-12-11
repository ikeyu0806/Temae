import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../features/attention/widgets/attention_badge.dart';
import '../../../features/terminal/widgets/command_footer.dart';
import '../../../shared/session/attention.dart';
import '../../../shared/session/shell_state.dart';
import '../../../shared/theme/temae_palette.dart';
import '../../../shared/theme/temae_theme.dart';
import '../workspaces.dart';

/// A workspace in the sidebar: its name, what the AI or the last command
/// is doing, and where it is.
class SeatCard extends StatefulWidget {
  const SeatCard({
    super.key,
    required this.workspace,
    required this.index,
    required this.selected,
    required this.onTap,
    required this.onClose,
    required this.onRename,
    this.shortcut,
  });

  final Workspace workspace;
  final int index;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onClose;
  final VoidCallback onRename;

  /// ⌘1–⌘8, or ⌘9 on the last tab.
  final String? shortcut;

  @override
  State<SeatCard> createState() => _SeatCardState();
}

class _SeatCardState extends State<SeatCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    final ws = widget.workspace;
    final pane = ws.attentionPane;
    final shell = pane.session.shell;
    final home = Platform.environment['HOME'];
    return ValueListenableBuilder<Attention>(
      valueListenable: pane.session.attention,
      builder: (context, attention, _) {
        final waiting = attention.kind == AttentionKind.ask;
        return MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: widget.onTap,
            onDoubleTap: widget.onRename,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                color: widget.selected
                    ? pal.seat
                    : _hover
                    ? pal.seat.withValues(alpha: 0.5)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: waiting
                      ? pal.warning.withValues(alpha: 0.7)
                      : widget.selected
                      ? pal.border
                      : Colors.transparent,
                ),
              ),
              child: Stack(
                children: [
                  if (widget.selected)
                    Positioned(
                      left: 0,
                      top: 10,
                      bottom: 10,
                      child: Container(
                        width: 3,
                        decoration: BoxDecoration(
                          color: pal.accent,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 9, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                ws.name,
                                overflow: TextOverflow.ellipsis,
                                style: minchoStyle(
                                  pal.ink,
                                  fontSize: 14,
                                  weight: widget.selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                            if (ws.length > 1 && !_hover) ...[
                              Tooltip(
                                message: '${ws.length} ペインに分割',
                                child: Row(
                                  children: [
                                    Icon(
                                      ws.zoomed
                                          ? Icons.crop_square
                                          : Icons.grid_view,
                                      size: 10.5,
                                      color: pal.textMuted,
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      '${ws.length}',
                                      style: monoStyle(
                                        pal.textMuted,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (_hover)
                              _CloseButton(pal: pal, onTap: widget.onClose)
                            else if (widget.shortcut != null)
                              Text(
                                widget.shortcut!,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: pal.textMuted,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        if (attention.kind != AttentionKind.none)
                          _AttentionLine(attention: attention, pane: pane)
                        else
                          _LastCommandLine(record: shell.last, pal: pal),
                        const SizedBox(height: 5),
                        _WhereLine(ws: ws, home: home, pal: pal),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AttentionLine extends StatelessWidget {
  const _AttentionLine({required this.attention, required this.pane});

  final Attention attention;
  final Pane pane;

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    final color = switch (attention.kind) {
      AttentionKind.ask => pal.warning,
      AttentionKind.done => pal.success,
      _ => pal.textMuted,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AttentionBadge(attention: pane.session.attention),
        if (attention.message.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            attention.message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, height: 1.45, color: color),
          ),
        ],
      ],
    );
  }
}

class _LastCommandLine extends StatelessWidget {
  const _LastCommandLine({required this.record, required this.pal});

  final CommandRecord? record;
  final TemaePalette pal;

  @override
  Widget build(BuildContext context) {
    final r = record;
    if (r == null) {
      return Text(
        'コマンド未実行',
        style: TextStyle(fontSize: 11, color: pal.textMuted),
      );
    }
    final color = r.isRunning
        ? pal.textMuted
        : r.succeeded
        ? pal.success
        : pal.failure;
    return Row(
      children: [
        StatusMark(
          running: r.isRunning,
          ok: r.succeeded,
          color: color,
          size: 8,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            r.command.isEmpty ? '（コマンド）' : r.command,
            overflow: TextOverflow.ellipsis,
            style: monoStyle(pal.textSecondary, fontSize: 11),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          r.isRunning
              ? '実行中'
              : r.succeeded
              ? formatDuration(r.duration!)
              : 'exit ${r.exitCode ?? '?'}',
          style: monoStyle(
            r.isRunning || r.succeeded ? pal.textMuted : pal.failure,
            fontSize: 10.5,
          ),
        ),
      ],
    );
  }
}

class _WhereLine extends StatelessWidget {
  const _WhereLine({required this.ws, required this.home, required this.pal});

  final Workspace ws;
  final String? home;
  final TemaePalette pal;

  @override
  Widget build(BuildContext context) {
    final git = ws.focused.context.git;
    final cwd = ws.focused.session.shell.cwd;
    return Row(
      children: [
        if (git != null) ...[
          Icon(Icons.call_split, size: 11, color: pal.accentText),
          const SizedBox(width: 3),
          Flexible(
            flex: 2,
            child: Text(
              git.branch,
              overflow: TextOverflow.ellipsis,
              style: monoStyle(pal.accentText, fontSize: 10.5),
            ),
          ),
          if (!git.clean)
            Text(
              ' ●${git.changed + git.untracked}',
              style: monoStyle(pal.warning, fontSize: 10),
            ),
          const SizedBox(width: 8),
        ],
        if (cwd != null)
          Flexible(
            flex: 3,
            child: Text(
              tildePath(cwd, home),
              overflow: TextOverflow.ellipsis,
              style: monoStyle(pal.textMuted, fontSize: 10.5),
            ),
          ),
      ],
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.pal, required this.onTap});

  final TemaePalette pal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'タブを閉じる（⌘⌥W）',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Icon(Icons.close, size: 13, color: pal.textMuted),
        ),
      ),
    );
  }
}
