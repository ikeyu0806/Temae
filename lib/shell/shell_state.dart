import 'dart:convert';

import 'package:material_ui/material_ui.dart';

/// One command run at the prompt: 一手.
class CommandRecord {
  CommandRecord({
    required this.command,
    required this.cwd,
    required this.startedAt,
  });

  final String command;
  final String? cwd;
  final DateTime startedAt;
  DateTime? finishedAt;
  int? exitCode;

  bool get isRunning => finishedAt == null;
  bool get succeeded => exitCode == 0;
  Duration? get duration => finishedAt?.difference(startedAt);
}

/// A notification a program sent through the terminal (OSC 9 / 777, or a
/// bell). AI CLIs use these to say they are waiting or finished.
class TerminalNotice {
  TerminalNotice({required this.title, required this.body, required this.at});

  final String title;
  final String body;
  final DateTime at;
}

/// What the shell has told us through Temae's integration: the current
/// folder, the PATH, and every command with its exit status.
class ShellState extends ChangeNotifier {
  ShellState({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  String? _cwd;
  String? _path;
  String? _pendingCommand;
  bool _integrated = false;
  final List<CommandRecord> _history = [];
  final List<TerminalNotice> _notices = [];

  /// The shell's current folder, from OSC 7.
  String? get cwd => _cwd;

  /// The shell's PATH, so version checks find the same tools you would.
  String? get path => _path;

  /// Whether Temae's zsh integration has reported in.
  bool get integrated => _integrated;

  List<CommandRecord> get history => List.unmodifiable(_history);
  CommandRecord? get last => _history.isEmpty ? null : _history.last;
  List<TerminalNotice> get notices => List.unmodifiable(_notices);

  int get failureCount =>
      _history.where((c) => !c.isRunning && !c.succeeded).length;

  /// Called for every OSC sequence the terminal does not handle itself.
  void handleOsc(String code, List<String> args) {
    switch (code) {
      case '7':
        _setCwd(args.join(';'));
      case '133':
        _handlePromptMark(args);
      case '7771':
        _handleTemae(args);
      case '9':
        // OSC 9 ; 4 ; … is ConEmu's progress report, not a notification.
        if (args.isNotEmpty && args.first != '4') {
          _notify('', args.join(';'));
        }
      case '777':
        // OSC 777 ; notify ; title ; body
        if (args.isNotEmpty && args.first == 'notify') {
          _notify(
            args.length > 1 ? args[1] : '',
            args.length > 2 ? args.sublist(2).join(';') : '',
          );
        }
    }
  }

  /// A bell counts only while a command runs: at the prompt it is just tab
  /// completion or a mistyped key.
  void handleBell() {
    if (last?.isRunning ?? false) _notify('', '');
  }

  void _setCwd(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'file') return;
    String dir;
    try {
      dir = Uri.decodeFull(uri.path);
    } on ArgumentError {
      dir = uri.path;
    }
    if (dir.isEmpty || dir == _cwd) return;
    _cwd = dir;
    notifyListeners();
  }

  void _handlePromptMark(List<String> args) {
    if (args.isEmpty) return;
    _integrated = true;
    switch (args.first) {
      case 'C':
        final command = _pendingCommand ?? '';
        _pendingCommand = null;
        _history.add(
          CommandRecord(command: command, cwd: _cwd, startedAt: _clock()),
        );
        notifyListeners();
      case 'D':
        final running = _history.isNotEmpty && _history.last.isRunning
            ? _history.last
            : null;
        if (running == null) return;
        running
          ..finishedAt = _clock()
          ..exitCode = args.length > 1 ? int.tryParse(args[1]) : null;
        notifyListeners();
    }
  }

  void _handleTemae(List<String> args) {
    if (args.length < 2) return;
    final value = _decode(args.sublist(1).join(';'));
    if (value == null) return;
    switch (args.first) {
      case 'cmd':
        _pendingCommand = value.trim();
      case 'path':
        if (value == _path) return;
        _path = value;
        notifyListeners();
    }
  }

  void _notify(String title, String body) {
    _notices.add(TerminalNotice(title: title, body: body, at: _clock()));
    notifyListeners();
  }

  static String? _decode(String b64) {
    try {
      return utf8.decode(base64.decode(b64), allowMalformed: true);
    } on FormatException {
      return null;
    }
  }
}
