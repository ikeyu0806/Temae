import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:temae/shared/theme/temae_palette.dart';
// ignore: implementation_imports
import 'package:xterm/src/ui/render.dart';
import 'package:xterm/xterm.dart';

/// Selects line [y] of [t] the way a drag does, and returns what ⌘C copies.
String? _select(Terminal t, int y) {
  final c = TerminalController();
  c.setSelection(
    t.buffer.createAnchor(0, y),
    t.buffer.createAnchor(t.viewWidth, y),
  );
  final sel = c.selection;
  return sel == null ? null : t.buffer.getText(sel);
}

void main() {
  group('what a selection copies', () {
    late Terminal t;
    setUp(() => t = Terminal(maxLines: 50)..resize(20, 5));

    test('after the scrollback is cleared', () {
      for (var i = 0; i < 12; i++) {
        t.write('line $i\r\n');
      }
      t.write('\x1b[3J');
      expect(_select(t, 0), 'line 8');
      t.write('more\r\nmore\r\n');
      expect(_select(t, 0), 'line 8');
    });

    test('after a resize that follows a cleared scrollback', () {
      for (var i = 0; i < 12; i++) {
        t.write('line $i\r\n');
      }
      t.write('\x1b[3J');
      t.resize(30, 5);
      expect(t.buffer.lines[0].getText(), 'line 8');
      expect(_select(t, 0), 'line 8');
    });

    test('once the scrollback is full, and after a resize then', () {
      for (var i = 0; i < 80; i++) {
        t.write('line $i\r\n');
      }
      final first = t.buffer.lines[0].getText();
      expect(_select(t, 0), first);
      t.resize(30, 5);
      expect(t.buffer.lines[0].getText(), first);
      expect(_select(t, 0), first);
    });

    test('in a full-screen program that has scrolled', () {
      t.write('\x1b[?1049h\x1b[H');
      for (var i = 0; i < 9; i++) {
        t.write('line $i\r\n');
      }
      for (var y = 0; y < 4; y++) {
        expect(_select(t, y), 'line ${5 + y}');
      }
    });

    test('after lines scroll down, or are inserted and deleted', () {
      t.write('\x1b[?1049h\x1b[Ha\r\nb\r\nc\r\nd\r\ne');
      t.write('\x1b[H\x1bM'); // reverse index at the top
      expect(
        [for (var y = 0; y < 5; y++) _select(t, y)],
        ['', 'a', 'b', 'c', 'd'],
      );
      t.write('\x1b[H\x1b[M');
      expect(
        [for (var y = 0; y < 5; y++) _select(t, y)],
        ['a', 'b', 'c', 'd', ''],
      );
      t.write('\x1b[H\x1b[2L');
      expect(
        [for (var y = 0; y < 5; y++) _select(t, y)],
        ['', '', 'a', 'b', 'c'],
      );
    });

    test('keeps gaps the cursor jumped over, and no trailing blanks', () {
      t.write('foo\x1b[3Cbar');
      expect(_select(t, 0), 'foo   bar');
      t.write('\r\n日本\x1b[1Cx');
      expect(_select(t, 1), '日本 x');
    });
  });

  group('in the view', () {
    final pal = TemaePalette.day;
    late Terminal t;
    late TerminalController c;
    late FocusNode node;
    late FocusNode other;
    late String clipboard;

    Future<void> pump(WidgetTester tester) async {
      t = Terminal();
      c = TerminalController();
      node = FocusNode();
      other = FocusNode();
      clipboard = 'before';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            children: [
              Focus(focusNode: other, autofocus: true, child: const SizedBox()),
              Expanded(
                child: RepaintBoundary(
                  key: const Key('view'),
                  child: TerminalView(
                    t,
                    controller: c,
                    focusNode: node,
                    theme: pal.terminalTheme,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
    }

    RenderTerminal render(WidgetTester tester) => tester
        .state<TerminalViewState>(find.byType(TerminalView))
        .renderTerminal;

    /// The middle of cell ([x], [y]).
    Offset cell(WidgetTester tester, int x, int y) {
      final r = render(tester);
      return r.localToGlobal(
        r.getOffset(CellOffset(x, y)) + r.cellSize.center(Offset.zero),
      );
    }

    /// A drag quicker than a press is noticed.
    Future<void> drag(WidgetTester tester, Offset from, Offset to) async {
      final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      await g.moveTo(Offset.lerp(from, to, 0.5)!);
      await g.moveTo(to);
      await g.up();
      await tester.pump();
    }

    Future<void> copy(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
    }

    testWidgets('a quick drag focuses the pane, so ⌘C copies', (tester) async {
      await pump(tester);
      t.write('hello world');
      await tester.pump();
      expect(other.hasFocus, isTrue);
      await drag(tester, cell(tester, 0, 0), cell(tester, 4, 0));
      expect(node.hasFocus, isTrue);
      await copy(tester);
      expect(clipboard, 'hello');
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('a click that clears a selection also focuses', (tester) async {
      await pump(tester);
      t.write('hello');
      await tester.pump();
      c.setSelection(t.buffer.createAnchor(0, 0), t.buffer.createAnchor(2, 0));
      await tester.tapAt(cell(tester, 8, 2), kind: PointerDeviceKind.mouse);
      // Past the wait for a double click.
      await tester.pump(const Duration(milliseconds: 400));
      expect(c.selection, isNull);
      expect(node.hasFocus, isTrue);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('a drag takes both halves of wide letters, either way', (
      tester,
    ) async {
      await pump(tester);
      t.write('日本語abc\r\nxyz');
      await tester.pump();
      String text() => t.buffer.getText(c.selection!);
      await drag(tester, cell(tester, 1, 0), cell(tester, 4, 0));
      expect(text(), '日本語');
      await drag(tester, cell(tester, 4, 0), cell(tester, 1, 0));
      expect(text(), '日本語');
      await drag(tester, cell(tester, 1, 1), cell(tester, 7, 0));
      expect(text(), 'bc\nxy');
    });

    testWidgets('⌘C on nothing leaves the clipboard alone', (tester) async {
      await pump(tester);
      node.requestFocus();
      await tester.pump();
      await drag(tester, cell(tester, 3, 3), cell(tester, 6, 3));
      await copy(tester);
      expect(clipboard, 'before');
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('letters show on the selection', (tester) async {
      await pump(tester);
      // Plain, reversed, and light on a dark background.
      t.write('MMMM\x1b[7mMMMM\x1b[0;97;40mMMMM');
      t.write('\x1b[?25l');
      c.setSelection(t.buffer.createAnchor(0, 0), t.buffer.createAnchor(12, 0));
      await tester.pump();
      final r = render(tester);
      final origin =
          r.localToGlobal(Offset.zero) -
          tester.getTopLeft(find.byKey(const Key('view')));
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('view')),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        int red(int x, int y) => data.getUint8((y * image.width + x) * 4);
        for (final start in [0, 4, 8]) {
          var sand = 0;
          var ink = 0;
          final a = origin + r.getOffset(CellOffset(start, 0));
          final b = origin + r.getOffset(CellOffset(start + 4, 1));
          for (var y = a.dy.ceil(); y < b.dy.floor(); y++) {
            for (var x = a.dx.ceil() + 1; x < b.dx.floor(); x++) {
              if (red(x, y) == 0xEF) sand++;
              if (red(x, y) < 0x60) ink++;
            }
          }
          expect(sand, greaterThan(0), reason: 'selection at $start');
          expect(ink, greaterThan(0), reason: 'letters at $start');
        }
      });
    });
  });
}
