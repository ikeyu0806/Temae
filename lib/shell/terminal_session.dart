import 'dart:convert';
import 'dart:io';

import 'package:flutter_pty/flutter_pty.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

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
    _start(integration, workingDirectory);
  }

  final String id;
  final Terminal terminal;
  final ShellState shell = ShellState();
  final TerminalController controller = TerminalController();

  late final Pty _pty;
  String title = '';
  int? exitCode;

  bool get exited => exitCode != null;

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
    shell.dispose();
    controller.dispose();
    super.dispose();
  }
}
