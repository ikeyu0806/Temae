import 'dart:convert';
import 'dart:io';

import 'package:flutter_pty/flutter_pty.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:xterm/xterm.dart';

import '../../shared/session/attention.dart';
import '../../shared/session/attention_source.dart';
import '../../shared/session/shell_state.dart';
import 'shell_integration.dart';

/// One pane: a zsh in a pseudo-terminal, drawn by xterm.
class TerminalSession extends ChangeNotifier implements AttentionSource {
  TerminalSession({
    required this.id,
    required ShellIntegration integration,
    String? workingDirectory,
    bool start = true,
  }) : terminal = Terminal(maxLines: 10000) {
    terminal.onPrivateOSC = _handleOsc;
    terminal.onBell = shell.handleBell;
    terminal.onTitleChange = (t) {
      title = t;
      notifyListeners();
    };
    shell.addListener(_onShellChanged);
    if (start) _start(integration, workingDirectory);
  }

  /// A session with no shell behind it, for tests.
  TerminalSession.detached({required this.id, String? cwd})
    : terminal = Terminal(maxLines: 1000) {
    if (cwd != null) shell.handleOsc('7', ['file://localhost$cwd']);
  }

  @override
  final String id;
  final Terminal terminal;
  final ShellState shell = ShellState();
  final TerminalController controller = TerminalController();

  /// Whether an AI (or any program) in this pane wants you.
  @override
  final ValueNotifier<Attention> attention = ValueNotifier(Attention.none);

  Pty? _pty;

  /// Where each prompt began (OSC 133 ; A), for ⌘↑ / ⌘↓.
  final List<CellAnchor> _prompts = [];
  String title = '';
  int? exitCode;
  int _seenNotices = 0;
  int _seenHistory = 0;

  bool get exited => exitCode != null;

  /// A short name for notifications and tabs: the folder, or the title.
  @override
  String get displayName {
    final cwd = shell.cwd;
    if (cwd != null) {
      final home = Platform.environment['HOME'];
      return cwd == home ? '~' : p.basename(cwd);
    }
    return title.isEmpty ? 'Temae' : title;
  }

  @override
  void setAttention(Attention value) => attention.value = value;

  void _handleOsc(String code, List<String> args) {
    if (code == '133' && args.isNotEmpty && args.first == 'A') {
      final buffer = terminal.buffer;
      final y = buffer.absoluteCursorY;
      if (y >= 0 && y < buffer.height) {
        _prompts.add(buffer.createAnchor(0, y));
        if (_prompts.length > 2000) _prompts.removeAt(0).dispose();
      }
    }
    shell.handleOsc(code, args);
  }

  /// The buffer lines where prompts start, top to bottom.
  List<int> get promptLines {
    _prompts.removeWhere((a) {
      if (a.attached) return false;
      a.dispose();
      return true;
    });
    return [for (final a in _prompts) a.y];
  }

  /// The shell's process id, or null without a shell.
  int? get pid => _pty?.pid;

  /// The folder the shell is in: what it last reported (OSC 7), or what the
  /// system says the shell process's working directory is.
  Future<String?> currentDirectory() async {
    final reported = shell.cwd;
    if (reported != null) return reported;
    final pid = this.pid;
    if (pid == null || exited) return null;
    try {
      final r = await Process.run('/usr/sbin/lsof', [
        '-a',
        '-p',
        '$pid',
        '-d',
        'cwd',
        '-Fn',
      ]).timeout(const Duration(seconds: 2));
      return parseLsofCwd(r.stdout as String);
    } on Object {
      return null;
    }
  }

  /// Reads the `n<path>` line of `lsof -Fn` output.
  static String? parseLsofCwd(String out) {
    for (final line in const LineSplitter().convert(out)) {
      if (line.startsWith('n/')) return line.substring(1);
    }
    return null;
  }

  /// Sends text to the shell as if typed.
  void send(String text) {
    if (!exited) _pty?.write(const Utf8Encoder().convert(text));
  }

  /// ⌘K: drops the scrollback and, at the prompt, asks the shell to redraw
  /// on a clean screen.
  void clear() {
    terminal.buffer.clearScrollback();
    final running = shell.last?.isRunning ?? false;
    if (running || !shell.integrated) {
      terminal.write('\x1b[H\x1b[2J');
    } else {
      send('\x0c');
    }
  }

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
    final pty = _pty = Pty.start(
      '/bin/zsh',
      arguments: ['-l'],
      workingDirectory: workingDirectory ?? home,
      environment: integration.environment(paneId: id),
      columns: terminal.viewWidth,
      rows: terminal.viewHeight,
    );

    pty.output
        .cast<List<int>>()
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(terminal.write);

    pty.exitCode.then(finish);

    terminal.onOutput = (data) {
      if (!exited) pty.write(const Utf8Encoder().convert(data));
    };
    terminal.onResize = (w, h, pw, ph) {
      if (!exited) pty.resize(h, w);
    };
  }

  /// The shell ended with [code] (`exit`, ⌃D, or it was killed).
  void finish(int code) {
    if (exited) return;
    exitCode = code;
    terminal.write('\r\n[zsh が終了しました（$code）]\r\n');
    notifyListeners();
  }

  @override
  void dispose() {
    if (!exited) _pty?.kill();
    for (final a in _prompts) {
      a.dispose();
    }
    shell.removeListener(_onShellChanged);
    shell.dispose();
    controller.dispose();
    attention.dispose();
    super.dispose();
  }
}
