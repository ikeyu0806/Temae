import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:temae/shared/session/shell_state.dart';
import 'package:xterm/xterm.dart';

String b64(String s) => base64.encode(utf8.encode(s));

void main() {
  late DateTime now;
  late ShellState state;
  late Terminal terminal;

  setUp(() {
    now = DateTime(2026, 12, 8, 10);
    state = ShellState(clock: () => now);
    terminal = Terminal()
      ..onPrivateOSC = state.handleOsc
      ..onBell = state.handleBell;
  });

  test('records commands with their exit codes through xterm', () {
    terminal.write(
      '\x1b]7;file://host/Users/me/work%20dir\x07'
      '\x1b]133;A\x07\$ ',
    );
    expect(state.cwd, '/Users/me/work dir');
    expect(state.integrated, isTrue);

    terminal.write('\x1b]7771;cmd;${b64('npm run build')}\x07\x1b]133;C\x07');
    expect(state.last!.command, 'npm run build');
    expect(state.last!.isRunning, isTrue);

    now = now.add(const Duration(milliseconds: 2400));
    terminal.write('error\r\n\x1b]133;D;1\x07\x1b]133;A\x07');
    expect(state.last!.isRunning, isFalse);
    expect(state.last!.exitCode, 1);
    expect(state.last!.succeeded, isFalse);
    expect(state.last!.duration, const Duration(milliseconds: 2400));
    expect(state.failureCount, 1);

    terminal.write(
      '\x1b]7771;cmd;${b64('true')}\x07\x1b]133;C\x07'
      '\x1b]133;D;0\x07',
    );
    expect(state.last!.succeeded, isTrue);
    expect(state.history, hasLength(2));
    expect(state.failureCount, 1);
  });

  test('ignores a finish mark with no running command', () {
    terminal.write('\x1b]133;D;0\x07');
    expect(state.history, isEmpty);
  });

  test('keeps the PATH the shell reports', () {
    terminal.write('\x1b]7771;path;${b64('/opt/homebrew/bin:/usr/bin')}\x07');
    expect(state.path, '/opt/homebrew/bin:/usr/bin');
  });

  test('collects OSC 9 and 777 notifications but not progress reports', () {
    terminal.write('\x1b]9;Claude needs your permission; really\x07');
    terminal.write('\x1b]9;4;1;50\x07');
    terminal.write('\x1b]777;notify;Codex;Done\x07');
    expect(state.notices.map((n) => (n.title, n.body)), [
      ('', 'Claude needs your permission; really'),
      ('Codex', 'Done'),
    ]);
  });

  test('a bell counts only while a command runs', () {
    terminal.write('\x07');
    expect(state.notices, isEmpty);
    terminal.write('\x1b]7771;cmd;${b64('claude')}\x07\x1b]133;C\x07\x07');
    expect(state.notices, hasLength(1));
  });
}
