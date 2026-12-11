import 'package:material_ui/material_ui.dart';

import '../../../shared/session/shell_state.dart';
import '../../../shared/theme/temae_palette.dart';
import '../../../shared/theme/temae_theme.dart';
import 'kettle_steam.dart';

/// The line below each terminal: how the last command (一手) ended.
class CommandFooter extends StatelessWidget {
  const CommandFooter({super.key, required this.shell});

  final ShellState shell;

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    return ListenableBuilder(
      listenable: shell,
      builder: (context, _) {
        final last = shell.last;
        return Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: last != null && !last.isRunning && !last.succeeded
                ? pal.failureBg
                : pal.surface,
            border: Border(top: BorderSide(color: pal.border)),
          ),
          child: Row(
            children: [
              if (last == null)
                Text(
                  shell.integrated ? 'コマンドを入力できます' : 'シェルを準備しています…',
                  style: TextStyle(fontSize: 11.5, color: pal.textMuted),
                )
              else
                Expanded(
                  child: _LastCommand(record: last, pal: pal),
                ),
              if (shell.history.isNotEmpty) ...[
                const SizedBox(width: 12),
                Text(
                  '${shell.history.length} コマンド'
                  '${shell.failureCount > 0 ? ' · 失敗 ${shell.failureCount}' : ''}',
                  style: TextStyle(fontSize: 11, color: pal.textMuted),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _LastCommand extends StatelessWidget {
  const _LastCommand({required this.record, required this.pal});

  final CommandRecord record;
  final TemaePalette pal;

  @override
  Widget build(BuildContext context) {
    final running = record.isRunning;
    final ok = record.succeeded;
    final color = running
        ? pal.textMuted
        : ok
        ? pal.success
        : pal.failure;
    return Row(
      children: [
        if (running)
          RunningMark(startedAt: record.startedAt)
        else
          StatusMark(running: running, ok: ok, color: color),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            record.command.isEmpty ? '（コマンド）' : record.command,
            overflow: TextOverflow.ellipsis,
            style: monoStyle(
              running ? pal.textSecondary : pal.text,
              fontSize: 11.5,
            ),
          ),
        ),
        const SizedBox(width: 10),
        if (!running) ...[
          if (!ok)
            Text(
              record.exitCode == null ? '失敗' : 'exit ${record.exitCode}',
              style: monoStyle(
                pal.failure,
                fontSize: 11,
              ).copyWith(fontWeight: FontWeight.w500),
            ),
          if (!ok) const SizedBox(width: 10),
          Text(
            formatDuration(record.duration!),
            style: monoStyle(pal.textMuted, fontSize: 11),
          ),
        ],
      ],
    );
  }
}

/// ◯ for success, ● for failure, a faint ring while running.
class StatusMark extends StatelessWidget {
  const StatusMark({
    super.key,
    required this.running,
    required this.ok,
    required this.color,
    this.size = 10,
  });

  final bool running;
  final bool ok;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: !running && !ok ? color : null,
        border: Border.all(color: color, width: running ? 1 : 1.6),
      ),
    );
  }
}

String formatDuration(Duration d) {
  final ms = d.inMilliseconds;
  if (ms < 60000) return '${(ms / 1000).toStringAsFixed(1)}s';
  final m = d.inMinutes;
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  if (m < 60) return '${m}m ${s}s';
  return '${d.inHours}h ${(m % 60).toString().padLeft(2, '0')}m';
}
