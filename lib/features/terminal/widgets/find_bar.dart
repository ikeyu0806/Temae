import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/temae_palette.dart';
import '../../../shared/theme/temae_theme.dart';
import '../terminal_search.dart';

/// ⌘F: a small slip of paper at the pane's top right. ⏎ / ⇧⏎ (or ⌘G /
/// ⌘⇧G) move between matches; esc puts it away.
class FindBar extends StatefulWidget {
  const FindBar({super.key, required this.search, required this.onDone});

  final TerminalSearch search;

  /// Called when the bar closes, to give the keyboard back to the pane.
  final VoidCallback onDone;

  @override
  State<FindBar> createState() => _FindBarState();
}

class _FindBarState extends State<FindBar> {
  final _text = TextEditingController();
  final _focus = FocusNode(debugLabel: 'find');

  @override
  void initState() {
    super.initState();
    widget.search.focusRequest.addListener(_takeFocus);
  }

  @override
  void didUpdateWidget(FindBar old) {
    super.didUpdateWidget(old);
    if (old.search != widget.search) {
      old.search.focusRequest.removeListener(_takeFocus);
      widget.search.focusRequest.addListener(_takeFocus);
    }
  }

  void _takeFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_text.text != widget.search.query) {
        _text.text = widget.search.query;
      }
      _focus.requestFocus();
      _text.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _text.text.length,
      );
    });
  }

  void _close() {
    widget.search.close();
    widget.onDone();
  }

  @override
  void dispose() {
    widget.search.focusRequest.removeListener(_takeFocus);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    final search = widget.search;
    return ListenableBuilder(
      listenable: search,
      builder: (context, _) {
        if (!search.isOpen) return const SizedBox.shrink();
        search
          ..matchColor = pal.warning.withValues(alpha: 0.25)
          ..currentColor = pal.warning.withValues(alpha: 0.6);
        final count = search.matches.isEmpty
            ? (search.query.isEmpty ? '' : 'なし')
            : '${search.current + 1} / ${search.matches.length}';
        return Container(
          width: 300,
          height: 34,
          padding: const EdgeInsets.only(left: 10, right: 4),
          decoration: BoxDecoration(
            color: pal.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: pal.border),
            boxShadow: [
              BoxShadow(
                color: pal.ink.withValues(alpha: pal.isDark ? 0.3 : 0.08),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(Icons.search, size: 14, color: pal.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Focus(
                  onKeyEvent: (node, event) {
                    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
                      return KeyEventResult.ignored;
                    }
                    final key = event.logicalKey;
                    if (key == LogicalKeyboardKey.escape) {
                      _close();
                      return KeyEventResult.handled;
                    }
                    if (key == LogicalKeyboardKey.enter ||
                        key == LogicalKeyboardKey.numpadEnter) {
                      if (HardwareKeyboard.instance.isShiftPressed) {
                        search.previous();
                      } else {
                        search.next();
                      }
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: TextField(
                    controller: _text,
                    focusNode: _focus,
                    onChanged: search.update,
                    cursorColor: pal.accentText,
                    cursorWidth: 1.5,
                    style: monoStyle(pal.ink, fontSize: 12.5),
                    decoration: InputDecoration.collapsed(
                      hintText: '検索',
                      hintStyle: TextStyle(fontSize: 12, color: pal.textMuted),
                    ),
                  ),
                ),
              ),
              Text(count, style: monoStyle(pal.textMuted, fontSize: 10.5)),
              _IconButton(
                icon: Icons.keyboard_arrow_up,
                tooltip: '前へ（⌘⇧G）',
                onTap: search.previous,
                pal: pal,
              ),
              _IconButton(
                icon: Icons.keyboard_arrow_down,
                tooltip: '次へ（⌘G）',
                onTap: search.next,
                pal: pal,
              ),
              _IconButton(
                icon: Icons.close,
                tooltip: '閉じる（esc）',
                onTap: _close,
                pal: pal,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _IconButton extends StatelessWidget {
  const _IconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.pal,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final TemaePalette pal;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Icon(icon, size: 15, color: pal.textSecondary),
        ),
      ),
    );
  }
}
