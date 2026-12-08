# xterm 4.0.0, patched for Temae

This is [xterm.dart](https://github.com/TerminalStudio/xterm.dart) 4.0.0
(MIT, see LICENSE) with two changes: where the text input's caret is
reported to the platform, and where the bar cursor is drawn.

Upstream reports the caret as a global rectangle with an identity
transform, computed before layout. On macOS that left the system's caret
indicator, and the IME's candidate window, at a stale spot near the top-left
of the terminal while you typed elsewhere.

The patch (`lib/src/ui/render.dart`, `lib/src/ui/custom_text_edit.dart`,
`lib/src/terminal_view.dart`):

- reports after the frame's layout, when the cursor and scroll offset are
  current, and again when focus changes;
- sends the view's real transform with a caret rectangle in the view's own
  coordinates, and also sets the composing rectangle;
- remembers the last position and sends it again when the input connection
  opens.

The bar and underline cursors were drawn at y = 0 of the view
(`lib/src/ui/painter.dart`), so a stray line showed on the first row while
the real cursor row was empty. They now draw at the cursor's row.
