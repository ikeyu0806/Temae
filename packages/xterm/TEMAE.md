# xterm 4.0.0, patched for Temae

This is [xterm.dart](https://github.com/TerminalStudio/xterm.dart) 4.0.0
(MIT, see LICENSE) with three changes: where the text input's caret is
reported to the platform, where the bar cursor is drawn, and how text is
selected and copied.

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

Selecting and copying (`test/features/terminal/selection_test.dart` in Temae covers these):

- The selection and search highlights were painted over the letters. They now
  go between the cells' backgrounds and the letters (`lib/src/ui/render.dart`,
  `lib/src/ui/painter.dart`).
- Lines lost track of where they are after the scrollback was cleared
  (`clear`, ⌘K), after a resize once the buffer's start had moved, and in
  programs that scroll a region, so selecting there copied nothing or the
  wrong text (`lib/src/utils/circular_buffer.dart`).
- A quick drag, or a click that clears a selection, did not take the keyboard
  focus, so ⌘C went elsewhere (`lib/src/terminal_view.dart`,
  `lib/src/ui/gesture/gesture_handler.dart`).
- A drag takes wide characters whole and includes both ends; blanks the cursor
  jumped over copy as spaces; copying only blanks leaves the clipboard alone.
