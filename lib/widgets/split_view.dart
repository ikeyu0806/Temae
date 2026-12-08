import 'package:material_ui/material_ui.dart';

import '../theme/temae_palette.dart';
import '../workspace/split_layout.dart';
import '../workspace/workspaces.dart';

/// A tab's panes laid out by its split tree, with dividers you can drag.
/// When the tab is zoomed (⌘⇧⏎) only the focused pane shows.
class SplitView extends StatelessWidget {
  const SplitView({
    super.key,
    required this.workspace,
    required this.workspaces,
    required this.paneBuilder,
  });

  final Workspace workspace;
  final Workspaces workspaces;
  final Widget Function(BuildContext context, Pane pane) paneBuilder;

  @override
  Widget build(BuildContext context) {
    if (workspace.zoomed || workspace.length == 1) {
      return paneBuilder(context, workspace.focused);
    }
    return _node(context, workspace.layout.root);
  }

  Widget _node(BuildContext context, SplitNode node) {
    return switch (node) {
      SplitLeaf(:final paneId) => paneBuilder(context, workspace.pane(paneId)!),
      SplitBranch() => _SplitBox(
        branch: node,
        first: _node(context, node.first),
        second: _node(context, node.second),
        onRatio: (r) => workspaces.setRatio(node, r),
      ),
    };
  }
}

class _SplitBox extends StatelessWidget {
  const _SplitBox({
    required this.branch,
    required this.first,
    required this.second,
    required this.onRatio,
  });

  final SplitBranch branch;
  final Widget first;
  final Widget second;
  final ValueChanged<double> onRatio;

  static const double _divider = 1;

  @override
  Widget build(BuildContext context) {
    final horizontal = branch.axis == SplitAxis.horizontal;
    return LayoutBuilder(
      builder: (context, box) {
        final total = (horizontal ? box.maxWidth : box.maxHeight) - _divider;
        final a = (total * branch.ratio).roundToDouble();
        final children = <Widget>[
          SizedBox(
            width: horizontal ? a : null,
            height: horizontal ? null : a,
            child: first,
          ),
          _Divider(
            horizontal: horizontal,
            onDrag: (delta) {
              if (total <= 0) return;
              onRatio(branch.ratio + delta / total);
            },
          ),
          Expanded(child: second),
        ];
        return horizontal
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              );
      },
    );
  }
}

/// A hairline between panes, like the seam between two sheets of paper.
/// Its grip is wider than the line, so it is easy to catch.
class _Divider extends StatefulWidget {
  const _Divider({required this.horizontal, required this.onDrag});

  final bool horizontal;
  final ValueChanged<double> onDrag;

  @override
  State<_Divider> createState() => _DividerState();
}

class _DividerState extends State<_Divider> {
  bool _active = false;

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    final h = widget.horizontal;
    return SizedBox(
      width: h ? 1 : null,
      height: h ? null : 1,
      child: OverflowBox(
        maxWidth: h ? 9 : null,
        maxHeight: h ? null : 9,
        child: MouseRegion(
          cursor: h
              ? SystemMouseCursors.resizeColumn
              : SystemMouseCursors.resizeRow,
          onEnter: (_) => setState(() => _active = true),
          onExit: (_) => setState(() => _active = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: h ? (d) => widget.onDrag(d.delta.dx) : null,
            onVerticalDragUpdate: h ? null : (d) => widget.onDrag(d.delta.dy),
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: h ? (_active ? 3 : 1) : double.infinity,
                height: h ? double.infinity : (_active ? 3 : 1),
                color: _active ? pal.accent : pal.border,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
