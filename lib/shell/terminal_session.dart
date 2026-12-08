import 'dart:convert';
import 'dart:io';

import 'package:flutter_pty/flutter_pty.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:xterm/xterm.dart';

import '../attention/attention.dart';
import 'shell_integration.dart';
import 'shell_state.dart';

/// One pane: a zsh in a pseudo-terminal, drawn by xterm.
class TerminalSession extends ChangeNotifier {
  TerminalSession({
    required this.id,
    required ShellIntegration integration,
    String? workingDirectory,
  }) : terminal = Terminal(maxLines: 10000) {
    terminal.onPrivateOSC = shell.handleOsc;
    terminal.onBell = shell.handleBell;
    terminal.onTitleChange = (t) {
      title = t;
      notifyListeners();
    };
    shell.addListener(_onShellChanged);
    _start(integration, workingDirectory);
  }

  final String id;
  final Terminal terminal;
  final ShellState shell = ShellState();
  final TerminalController controller = TerminalController();

  /// Whether an AI (or any program) in this pane wants you.
  final ValueNotifier<Attention> attention = ValueNotifier(Attention.none);

  late final Pty _pty;
  String title = '';
  int? exitCode;
  int _seenNotices = 0;
  int _seenHistory = 0;

  bool get exited => exitCode != null;

  /// A short name for notifications and tabs: the folder, or the title.
  String get displayName {
    final cwd = shell.cwd;
    if (cwd != null) {
      final home = Platform.environment['HOME'];
      return cwd == home ? '~' : p.basename(cwd);
    }
    return title.isEmpty ? 'Temae' : title;
  }

  void setAttention(Attention value) => attention.value = value;

  /// You answered (typed in this pane): the lantern goes out.
  void acknowledge() {
    if (attention.value.kind.wantsYou) attention.value = Attention.none;
  }

  void _onShellChanged() {
    // OSC 9 / 777 notifications and bells while a command runs.
    final notices = shell.notices;
    if (notices.length > _seenNotices) {
      final n = notices.last;
      _seenNotices = notices.length;
      setAttention(
        Attention(
          AttentionKind.ask,
          message: n.body,
          source: n.title.isEmpty ? 'ターミナル通知' : n.title,
          at: n.at,
        ),
      );
    }
    // When the AI CLI itself exits, "考え中" no longer applies.
    final history = shell.history;
    final last = shell.last;
    if (history.length == _seenHistory && last != null && !last.isRunning) {
      if (attention.value.kind == AttentionKind.working) {
        setAttention(Attention.none);
      }
    }
    _seenHistory = history.length;
  }

  void _start(ShellIntegration integration, String? workingDirectory) {
    final home = Platform.environment['HOME'];
    _pty = Pty.start(
      '/bin/zsh',
      arguments: ['-l'],
      workingDirectory: workingDirectory ?? home,
      environment: integration.environment(paneId: id),
      columns: terminal.viewWidth,
      rows: terminal.viewHeight,
    );

    _pty.output
        .cast<List<int>>()
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(terminal.write);

    _pty.exitCode.then((code) {
      exitCode = code;
      terminal.write('\r\n[zsh が終了しました（$code）]\r\n');
      notifyListeners();
    });

    terminal.onOutput = (data) {
      if (!exited) _pty.write(const Utf8Encoder().convert(data));
    };
    terminal.onResize = (w, h, pw, ph) {
      if (!exited) _pty.resize(h, w);
    };
  }

  @override
  void dispose() {
    if (!exited) _pty.kill();
    shell.removeListener(_onShellChanged);
    shell.dispose();
    controller.dispose();
    attention.dispose();
    super.dispose();
  }
}
