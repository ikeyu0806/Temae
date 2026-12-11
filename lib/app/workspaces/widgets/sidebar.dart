import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/temae_palette.dart';
import '../../../shared/theme/temae_theme.dart';
import '../../../shared/widgets/washi.dart';
import '../../settings/temae_settings.dart';
import '../workspaces.dart';
import 'font_size_control.dart';
import 'seat_card.dart';

/// The left column: the brand, your workspaces (席) with what each is doing,
/// and the text size.
class Sidebar extends StatelessWidget {
  const Sidebar({
    super.key,
    required this.workspaces,
    required this.settings,
    required this.onRename,
  });

  final Workspaces workspaces;
  final TemaeSettings settings;

  /// Double-click a seat (or ⌘⇧R) to name it.
  final void Function(int index) onRename;

  static const double width = 252;

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Room for the traffic lights, and a place to drag the window.
          WindowDragArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 46, 18, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Temae',
                    style: minchoStyle(
                      pal.ink,
                      fontSize: 22,
                      weight: FontWeight.w600,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _SectionLabel(pal: pal, label: 'タブ', hint: '⌘T で追加'),
          Expanded(
            child: ListenableBuilder(
              listenable: workspaces,
              builder: (context, _) {
                final items = workspaces.items;
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                  itemCount: items.length,
                  itemBuilder: (context, i) => SeatCard(
                    workspace: items[i],
                    index: i,
                    selected: i == workspaces.selectedIndex,
                    onTap: () => workspaces.select(i),
                    onClose: () => workspaces.close(i),
                    onRename: () => onRename(i),
                    shortcut: i < 8
                        ? '⌘${i + 1}'
                        : i == items.length - 1
                        ? '⌘9'
                        : null,
                  ),
                );
              },
            ),
          ),
          _NewSeatButton(pal: pal, onTap: workspaces.newTab),
          Divider(height: 1, thickness: 1, color: pal.border),
          FontSizeControl(settings: settings, pal: pal),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.pal,
    required this.label,
    required this.hint,
  });

  final TemaePalette pal;
  final String label;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 18, 6),
      child: Row(
        children: [
          Text(label, style: minchoStyle(pal.textSecondary, fontSize: 12.5)),
          const SizedBox(width: 10),
          Expanded(child: Container(height: 1, color: pal.border)),
          const SizedBox(width: 10),
          Text(hint, style: TextStyle(fontSize: 10.5, color: pal.textMuted)),
        ],
      ),
    );
  }
}

class _NewSeatButton extends StatelessWidget {
  const _NewSeatButton({required this.pal, required this.onTap});

  final TemaePalette pal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: pal.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add, size: 14, color: pal.textSecondary),
              const SizedBox(width: 6),
              Text(
                'タブを追加',
                style: minchoStyle(pal.textSecondary, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
