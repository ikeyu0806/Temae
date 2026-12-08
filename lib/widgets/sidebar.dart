import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../attention/attention.dart';
import '../settings/temae_settings.dart';
import '../shell/shell_state.dart';
import '../theme/temae_palette.dart';
import '../theme/temae_theme.dart';
import '../workspace/workspaces.dart';
import 'attention_badge.dart';
import 'command_footer.dart';
import 'washi.dart';

/// The left column: the brand, your workspaces (席) with what each is doing,
/// and the text size.
class Sidebar extends StatelessWidget {
  const Sidebar({
    super.key,
    required this.workspaces,
    required this.settings,
    required this.onRename,
  });

  final Workspaces workspaces;
  final TemaeSettings settings;

  /// Double-click a seat (or ⌘⇧R) to name it.
  final void Function(int index) onRename;

  static const double width = 252;

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Room for the traffic lights, and a place to drag the window.
          WindowDragArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 46, 18, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '点前',
                    style: minchoStyle(
                      pal.ink,
                      fontSize: 22,
                      weight: FontWeight.w600,
                      letterSpacing: 6,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      'temae',
                      style: minchoStyle(
                        pal.textMuted,
                        fontSize: 10.5,
                        letterSpacing: 2.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _SectionLabel(pal: pal, label: '席', hint: '⌘T で増やす'),
          Expanded(
            child: ListenableBuilder(
              listenable: workspaces,
              builder: (context, _) {
                final items = workspaces.items;
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                  itemCount: items.length,
                  itemBuilder: (context, i) => _SeatCard(
                    workspace: items[i],
                    index: i,
                    selected: i == workspaces.selectedIndex,
                    onTap: () => workspaces.select(i),
                    onClose: () => workspaces.close(i),
                    onRename: () => onRename(i),
                    shortcut: i < 8
                        ? '⌘${i + 1}'
                        : i == items.length - 1
                        ? '⌘9'
                        : null,
                  ),
                );
              },
            ),
          ),
          _NewSeatButton(pal: pal, onTap: workspaces.newTab),
          Divider(height: 1, thickness: 1, color: pal.border),
          _FontSizeControl(settings: settings, pal: pal),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.pal,
    required this.label,
    required this.hint,
  });

  final TemaePalette pal;
  final String label;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 18, 6),
      child: Row(
        children: [
          Text(label, style: minchoStyle(pal.textSecondary, fontSize: 12.5)),
          const SizedBox(width: 10),
          Expanded(child: Container(height: 1, color: pal.border)),
          const SizedBox(width: 10),
          Text(hint, style: TextStyle(fontSize: 10.5, color: pal.textMuted)),
        ],
      ),
    );
  }
}

/// A workspace in the sidebar: its name, what the AI or the last command
/// is doing, and where it is.
class _SeatCard extends StatefulWidget {
  const _SeatCard({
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
  State<_SeatCard> createState() => _SeatCardState();
}

class _SeatCardState extends State<_SeatCard> {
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
                                message: '${ws.length} 面に分割',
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
        'まだ一手も打っていません',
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
      message: '席を閉じる（⌘⌥W）',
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

class _NewSeatButton extends StatelessWidget {
  const _NewSeatButton({required this.pal, required this.onTap});

  final TemaePalette pal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: pal.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add, size: 14, color: pal.textSecondary),
              const SizedBox(width: 6),
              Text(
                '新しい席',
                style: minchoStyle(pal.textSecondary, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 文字 [あ] 13 [あ]: change the terminal's text size at any time.
class _FontSizeControl extends StatelessWidget {
  const _FontSizeControl({required this.settings, required this.pal});

  final TemaeSettings settings;
  final TemaePalette pal;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final size = settings.fontSize;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 12),
          child: Row(
            children: [
              Text('文字', style: minchoStyle(pal.textSecondary, fontSize: 12)),
              const SizedBox(width: 6),
              _SizeButton(
                pal: pal,
                glyphSize: 11,
                tooltip: '小さく（⌘−）',
                onTap: size > TemaeSettings.minFontSize
                    ? settings.shrinkFont
                    : null,
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 2,
                    activeTrackColor: pal.accent,
                    inactiveTrackColor: pal.border,
                    thumbColor: pal.ink,
                    overlayShape: SliderComponentShape.noOverlay,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                  ),
                  child: Slider(
                    value: size,
                    min: TemaeSettings.minFontSize,
                    max: TemaeSettings.maxFontSize,
                    divisions:
                        (TemaeSettings.maxFontSize - TemaeSettings.minFontSize)
                            .round(),
                    onChanged: (v) => settings.fontSize = v,
                  ),
                ),
              ),
              _SizeButton(
                pal: pal,
                glyphSize: 16,
                tooltip: '大きく（⌘＋）',
                onTap: size < TemaeSettings.maxFontSize
                    ? settings.growFont
                    : null,
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: 'クリックで標準に戻す（⌘0）',
                child: InkWell(
                  onTap: settings.resetFont,
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    width: 24,
                    child: Text(
                      size.round().toString(),
                      textAlign: TextAlign.center,
                      style: monoStyle(pal.textSecondary, fontSize: 11),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SizeButton extends StatelessWidget {
  const _SizeButton({
    required this.pal,
    required this.glyphSize,
    required this.tooltip,
    required this.onTap,
  });

  final TemaePalette pal;
  final double glyphSize;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: 24,
          height: 24,
          child: Center(
            child: Text(
              'あ',
              style: minchoStyle(
                onTap == null ? pal.border : pal.ink,
                fontSize: glyphSize,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
