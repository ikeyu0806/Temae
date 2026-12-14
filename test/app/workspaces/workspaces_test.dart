import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:temae/app/commands/app_shortcuts.dart';
import 'package:temae/features/attention/attention_center.dart';
import 'package:temae/features/attention/native_bridge.dart';
import 'package:temae/features/terminal/shell_integration.dart';
import 'package:temae/features/terminal/terminal_search.dart';
import 'package:temae/features/terminal/terminal_session.dart';
import 'package:temae/app/platform/window_control.dart';
import 'package:temae/app/workspaces/split_layout.dart';
import 'package:temae/app/workspaces/workspaces.dart';
import 'package:xterm/xterm.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late String a;
  late String b;
  late Workspaces ws;

  setUp(() {
    root = Directory.systemTemp.createTempSync('temae-ws');
    a = (Directory('${root.path}/a')..createSync()).path;
    b = (Directory('${root.path}/b')..createSync()).path;
    ws = Workspaces(
      integration: ShellIntegration(root: root.path),
      attention: AttentionCenter(bridge: NativeBridge()),
      sessionFactory: (id, cwd) => TerminalSession.detached(id: id, cwd: cwd),
    );
  });

  tearDown(() => root.deleteSync(recursive: true));

  String? cwdOf(Pane p) => p.session.shell.cwd;

  test('splits and new tabs start in the focused pane\'s folder', () async {
    ws.add(cwd: a);
    final split = await ws.newSplit(SplitDirection.right);
    expect(cwdOf(split!), a);
    expect(ws.selected!.length, 2);
    expect(ws.focusedPane, split);

    final tab = await ws.newTab();
    expect(cwdOf(tab.focused), a);
    expect(ws.items.length, 2);
    expect(ws.selectedIndex, 1);
  });

  test('closing a split focuses its neighbour; ⌘⇧T puts it back', () {
    final tab = ws.add(cwd: a);
    final first = tab.focused;
    final second = ws.split(SplitDirection.down, cwd: b)!;
    ws.closePane();
    expect(tab.length, 1);
    expect(ws.focusedPane, first);

    ws.reopenClosed();
    expect(tab.length, 2);
    final back = ws.focusedPane!;
    expect(back, isNot(second));
    expect(cwdOf(back), b);
    expect(tab.layout.neighbor(first.id, SplitDirection.down), back.id);
  });

  test('closing a tab and reopening it keeps its splits and name', () {
    ws.add(cwd: a);
    ws.add(cwd: a);
    ws.split(SplitDirection.right, cwd: b);
    ws.rename(1, '作業');
    ws.closeSelected();
    expect(ws.items.length, 1);

    ws.reopenClosed();
    expect(ws.items.length, 2);
    expect(ws.selectedIndex, 1);
    final tab = ws.selected!;
    expect(tab.name, '作業');
    expect(tab.panes.map(cwdOf), [a, b]);
    expect(cwdOf(tab.focused), b);
  });

  test('a pane whose shell exits cleanly closes; a failed one stays', () async {
    final tab = ws.add(cwd: a);
    final first = tab.focused;
    final second = ws.split(SplitDirection.right, cwd: b)!;
    final third = ws.split(SplitDirection.down, cwd: b)!;

    second.session.finish(0);
    await Future<void>.delayed(Duration.zero);
    expect(tab.panes, [first, third]);

    third.session.finish(1);
    await Future<void>.delayed(Duration.zero);
    expect(tab.panes, [first, third]);
  });

  test('the last pane of the last tab is replaced, never left empty', () {
    ws.add(cwd: a);
    ws.closePane();
    expect(ws.items.length, 1);
    expect(cwdOf(ws.focusedPane!), a);
  });

  test('focus moves by direction and by order; zoom shows one pane', () {
    final tab = ws.add(cwd: a);
    final left = tab.focused;
    final right = ws.split(SplitDirection.right, cwd: a)!;
    ws.focusDirection(SplitDirection.left);
    expect(ws.focusedPane, left);
    ws.cycleSplit(1);
    expect(ws.focusedPane, right);
    ws.toggleZoom();
    expect(tab.zoomed, isTrue);
    ws.cycleSplit(-1);
    expect(tab.zoomed, isFalse);
    expect(ws.focusedPane, left);
    ws.resize(SplitDirection.right);
    expect((tab.layout.root as SplitBranch).ratio, closeTo(0.55, 1e-9));
    ws.equalize();
    expect((tab.layout.root as SplitBranch).ratio, 0.5);
  });

  test('a notification finds the pane in any tab', () {
    ws.add(cwd: a);
    final target = ws.split(SplitDirection.right, cwd: b)!;
    ws.add(cwd: a);
    ws.focusPaneId(target.id);
    expect(ws.selectedIndex, 0);
    expect(ws.focusedPane, target);
  });

  test('the layout is saved and restored with folders', () {
    ws.add(cwd: a);
    ws.split(SplitDirection.down, cwd: b);
    ws.add(cwd: b);
    ws.rename(1, 'ログ');
    ws.select(0);
    final json = ws.toJson();

    final again = Workspaces(
      integration: ws.integration,
      attention: ws.attention,
      sessionFactory: (id, cwd) => TerminalSession.detached(id: id, cwd: cwd),
    );
    expect(again.restore(json), isTrue);
    expect(again.items.length, 2);
    expect(again.selectedIndex, 0);
    expect(again.items[0].panes.map(cwdOf), [a, b]);
    expect(cwdOf(again.items[0].focused), b);
    expect(again.items[1].name, 'ログ');
    expect(again.restore({'tabs': 'nope'}), isFalse);
  });

  test('the keymap gives each key one command', () {
    final seen = <String>{};
    for (final MapEntry(key: command, value: binds) in keymap.entries) {
      for (final k in binds) {
        final id = '${k.key.keyId} ${k.meta} ${k.shift} ${k.ctrl} ${k.alt}';
        expect(seen.add(id), isTrue, reason: '$command reuses a key');
      }
    }
    TemaeCommand? cmd(
      LogicalKeyboardKey k, {
      bool meta = false,
      bool shift = false,
      bool ctrl = false,
      bool alt = false,
    }) => commandFor(k, meta: meta, shift: shift, ctrl: ctrl, alt: alt);
    expect(cmd(LogicalKeyboardKey.keyD, meta: true), TemaeCommand.splitRight);
    expect(
      cmd(LogicalKeyboardKey.keyD, meta: true, shift: true),
      TemaeCommand.splitDown,
    );
    expect(
      cmd(LogicalKeyboardKey.equal, meta: true, ctrl: true),
      TemaeCommand.equalizeSplits,
    );
    expect(cmd(LogicalKeyboardKey.equal, meta: true), TemaeCommand.fontGrow);
    expect(cmd(LogicalKeyboardKey.tab, ctrl: true), TemaeCommand.nextTab);
    expect(cmd(LogicalKeyboardKey.keyC, meta: true), isNull);
  });

  test('find counts wide characters as two cells', () {
    final t = Terminal()..write('abc 日本語 abc\r\nABC\r\n');
    final found = searchBuffer(t.buffer, 'abc');
    expect(found, const [
      SearchMatch(0, 0, 3),
      SearchMatch(0, 11, 14),
      SearchMatch(1, 0, 3),
    ]);
    expect(searchBuffer(t.buffer, '本語'), const [SearchMatch(0, 6, 10)]);
  });

  test('lsof output and app bundle paths', () {
    expect(
      TerminalSession.parseLsofCwd('p123\nfcwd\nn/Users/me/work\n'),
      '/Users/me/work',
    );
    expect(TerminalSession.parseLsofCwd(''), isNull);
    expect(
      WindowControl.appBundle('/Applications/Temae.app/Contents/MacOS/Temae'),
      '/Applications/Temae.app',
    );
    expect(WindowControl.appBundle('/usr/bin/dart'), isNull);
  });
}
