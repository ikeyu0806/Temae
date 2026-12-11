import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/theme/temae_palette.dart';
import '../../shared/theme/temae_theme.dart';

/// One line of the palette: what it does, its keys, and how to do it.
class PaletteItem {
  const PaletteItem({
    required this.label,
    this.keys = '',
    this.group = '',
    required this.run,
  });

  final String label;
  final String keys;
  final String group;
  final VoidCallback run;
}

/// Whether every character of [query] appears in [text], in order.
bool fuzzyMatch(String text, String query) {
  final t = text.toLowerCase();
  var i = 0;
  for (final ch in query.toLowerCase().replaceAll(' ', '').split('')) {
    i = t.indexOf(ch, i);
    if (i < 0) return false;
    i++;
  }
  return true;
}

/// ⌘⇧P: type to narrow the commands and seats, ↑↓ to choose, ⏎ to run.
Future<void> showCommandPalette(
  BuildContext context,
  List<PaletteItem> items,
) async {
  final chosen = await showGeneralDialog<PaletteItem>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'コマンドパレットを閉じる',
    barrierColor: Colors.black.withValues(alpha: 0.08),
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (context, _, _) => _Palette(items: items),
    transitionBuilder: (context, anim, _, child) =>
        FadeTransition(opacity: anim, child: child),
  );
  chosen?.run();
}

class _Palette extends StatefulWidget {
  const _Palette({required this.items});

  final List<PaletteItem> items;

  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  String _query = '';
  int _index = 0;

  static const double _rowHeight = 34;

  List<PaletteItem> get _shown => [
    for (final item in widget.items)
      if (fuzzyMatch('${item.group} ${item.label}', _query)) item,
  ];

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _move(int step, int count) {
    if (count == 0) return;
    setState(() => _index = (_index + step) % count);
    if (_index < 0) _index += count;
    final top = _index * _rowHeight;
    if (!_scroll.hasClients) return;
    final view = _scroll.position.viewportDimension;
    if (top < _scroll.offset) {
      _scroll.jumpTo(top);
    } else if (top + _rowHeight > _scroll.offset + view) {
      _scroll.jumpTo(top + _rowHeight - view);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    final shown = _shown;
    if (_index >= shown.length) _index = shown.isEmpty ? 0 : shown.length - 1;
    return Align(
      alignment: const Alignment(0, -0.7),
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 520,
          constraints: const BoxConstraints(maxHeight: 420),
          decoration: BoxDecoration(
            color: pal.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: pal.border),
            boxShadow: [
              BoxShadow(
                color: pal.ink.withValues(alpha: pal.isDark ? 0.4 : 0.12),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Focus(
                  onKeyEvent: (node, event) {
                    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
                      return KeyEventResult.ignored;
                    }
                    final key = event.logicalKey;
                    if (key == LogicalKeyboardKey.arrowDown ||
                        (key == LogicalKeyboardKey.keyN &&
                            HardwareKeyboard.instance.isControlPressed)) {
                      _move(1, shown.length);
                      return KeyEventResult.handled;
                    }
                    if (key == LogicalKeyboardKey.arrowUp ||
                        (key == LogicalKeyboardKey.keyP &&
                            HardwareKeyboard.instance.isControlPressed)) {
                      _move(-1, shown.length);
                      return KeyEventResult.handled;
                    }
                    if (key == LogicalKeyboardKey.enter ||
                        key == LogicalKeyboardKey.numpadEnter) {
                      if (shown.isNotEmpty) {
                        Navigator.of(context).pop(shown[_index]);
                      }
                      return KeyEventResult.handled;
                    }
                    if (key == LogicalKeyboardKey.escape) {
                      Navigator.of(context).pop();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: TextField(
                    controller: _text,
                    autofocus: true,
                    cursorColor: pal.accentText,
                    style: TextStyle(fontSize: 14, color: pal.ink),
                    onChanged: (v) => setState(() {
                      _query = v;
                      _index = 0;
                    }),
                    decoration: InputDecoration.collapsed(
                      hintText: 'コマンドやタブの名前',
                      hintStyle: TextStyle(fontSize: 13, color: pal.textMuted),
                    ),
                  ),
                ),
              ),
              Divider(height: 1, thickness: 1, color: pal.border),
              Flexible(
                child: shown.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          '見つかりません',
                          style: TextStyle(fontSize: 12, color: pal.textMuted),
                        ),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        shrinkWrap: true,
                        itemExtent: _rowHeight,
                        itemCount: shown.length,
                        itemBuilder: (context, i) => _Row(
                          item: shown[i],
                          selected: i == _index,
                          pal: pal,
                          onTap: () => Navigator.of(context).pop(shown[i]),
                          onHover: () => setState(() => _index = i),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.item,
    required this.selected,
    required this.pal,
    required this.onTap,
    required this.onHover,
  });

  final PaletteItem item;
  final bool selected;
  final TemaePalette pal;
  final VoidCallback onTap;
  final VoidCallback onHover;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => onHover(),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? pal.seat : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              if (item.group.isNotEmpty) ...[
                Text(
                  item.group,
                  style: minchoStyle(pal.textMuted, fontSize: 11.5),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  item.label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: pal.ink),
                ),
              ),
              Text(item.keys, style: monoStyle(pal.textMuted, fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}

/// ⌘⇧R: a quiet dialog for the seat's name. Returns null if cancelled.
Future<String?> showRenameDialog(BuildContext context, String current) {
  // Not disposed: the dialog's closing animation still reads it.
  final text = TextEditingController(text: current);
  final pal = TemaePalette.of(context);
  return showDialog<String>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.08),
    builder: (context) => AlertDialog(
      backgroundColor: pal.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: pal.border),
      ),
      title: Text('タブの名前', style: minchoStyle(pal.ink, fontSize: 16)),
      content: SizedBox(
        width: 320,
        child: TextField(
          controller: text,
          autofocus: true,
          cursorColor: pal.accentText,
          style: TextStyle(fontSize: 14, color: pal.ink),
          decoration: InputDecoration(
            hintText: '空にするとフォルダ名に戻ります',
            hintStyle: TextStyle(fontSize: 12, color: pal.textMuted),
          ),
          onSubmitted: (v) => Navigator.of(context).pop(v),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('キャンセル', style: TextStyle(color: pal.textSecondary)),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(text.text),
          child: Text('変更', style: TextStyle(color: pal.accentText)),
        ),
      ],
    ),
  );
}
