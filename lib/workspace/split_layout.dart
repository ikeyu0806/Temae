import 'dart:math' as math;

/// Which way a split opens, a focus moves or a divider is pushed.
enum SplitDirection {
  left,
  right,
  up,
  down;

  /// Left and right cut the space side by side; up and down stack it.
  SplitAxis get axis => this == left || this == right
      ? SplitAxis.horizontal
      : SplitAxis.vertical;

  /// Whether this direction points toward the end of its axis.
  bool get forward => this == right || this == down;
}

/// [horizontal] lays the two sides left and right, [vertical] top and bottom.
enum SplitAxis { horizontal, vertical }

/// A rectangle in the unit square the tab's panes share.
class UnitRect {
  const UnitRect(this.left, this.top, this.width, this.height);

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
  double get centerX => left + width / 2;
  double get centerY => top + height / 2;

  @override
  String toString() => 'UnitRect($left, $top, $width, $height)';
}

/// A node of a tab's split tree: a pane, or a split of two nodes.
sealed class SplitNode {
  SplitBranch? parent;

  /// The panes under this node, left to right and top to bottom.
  Iterable<String> get leaves;

  Map<String, Object?> toJson(Object? Function(String paneId) leafData);
}

/// A pane, named by its id.
class SplitLeaf extends SplitNode {
  SplitLeaf(this.paneId);

  final String paneId;

  @override
  Iterable<String> get leaves => [paneId];

  @override
  Map<String, Object?> toJson(Object? Function(String paneId) leafData) => {
    'pane': leafData(paneId),
  };
}

/// Two nodes sharing a space. [ratio] is the share of [first].
class SplitBranch extends SplitNode {
  SplitBranch(this.axis, this.first, this.second, {this.ratio = 0.5}) {
    first.parent = this;
    second.parent = this;
  }

  final SplitAxis axis;
  SplitNode first;
  SplitNode second;
  double ratio;

  @override
  Iterable<String> get leaves => [...first.leaves, ...second.leaves];

  void replace(SplitNode old, SplitNode next) {
    if (identical(first, old)) {
      first = next;
    } else if (identical(second, old)) {
      second = next;
    } else {
      throw ArgumentError('not a child');
    }
    next.parent = this;
  }

  @override
  Map<String, Object?> toJson(Object? Function(String paneId) leafData) => {
    'axis': axis.name,
    'ratio': ratio,
    'first': first.toJson(leafData),
    'second': second.toJson(leafData),
  };
}

/// Where a closed pane stood, so it can be put back (⌘⇧T).
class ClosedPanePlace {
  const ClosedPanePlace({required this.neighbor, required this.direction});

  /// The pane next to it when it closed.
  final String neighbor;

  /// Which side of [neighbor] it was on.
  final SplitDirection direction;
}

/// How a tab's space is shared among its panes: a binary tree of splits,
/// like Ghostty's. Pure data, so it can be tested and saved.
class SplitLayout {
  SplitLayout(String paneId) : _root = SplitLeaf(paneId);

  SplitLayout._(this._root);

  static const double minRatio = 0.1;
  static const double maxRatio = 0.9;

  SplitNode _root;
  SplitNode get root => _root;

  /// The panes in reading order (for ⌘] and ⌘[).
  List<String> get panes => _root.leaves.toList();

  int get length => panes.length;

  bool contains(String paneId) => _leaf(paneId) != null;

  SplitLeaf? _leaf(String paneId, [SplitNode? from]) {
    final node = from ?? _root;
    return switch (node) {
      SplitLeaf() => node.paneId == paneId ? node : null,
      SplitBranch() =>
        _leaf(paneId, node.first) ?? _leaf(paneId, node.second),
    };
  }

  /// Opens [newPane] beside [paneId], on its [direction] side, sharing its
  /// space half and half.
  void split(String paneId, String newPane, SplitDirection direction) {
    final leaf = _leaf(paneId);
    if (leaf == null) throw ArgumentError('no pane $paneId');
    if (contains(newPane)) throw ArgumentError('pane $newPane exists');
    final parent = leaf.parent;
    final added = SplitLeaf(newPane);
    // The new leaf's parent is set by the branch; build before re-parenting.
    final branch = direction.forward
        ? SplitBranch(direction.axis, leaf, added)
        : SplitBranch(direction.axis, added, leaf);
    if (parent == null) {
      _root = branch..parent = null;
    } else {
      parent.replace(leaf, branch);
    }
  }

  /// Removes a pane; its sibling takes the space. Returns where it stood,
  /// or null when it was the only pane (which stays: a tab is never empty).
  ClosedPanePlace? remove(String paneId) {
    final leaf = _leaf(paneId);
    if (leaf == null) return null;
    final parent = leaf.parent;
    if (parent == null) return null;
    final wasFirst = identical(parent.first, leaf);
    final sibling = wasFirst ? parent.second : parent.first;
    final grand = parent.parent;
    if (grand == null) {
      _root = sibling..parent = null;
    } else {
      grand.replace(parent, sibling);
    }
    final neighbor = wasFirst ? sibling.leaves.first : sibling.leaves.last;
    final direction = switch ((parent.axis, wasFirst)) {
      (SplitAxis.horizontal, true) => SplitDirection.left,
      (SplitAxis.horizontal, false) => SplitDirection.right,
      (SplitAxis.vertical, true) => SplitDirection.up,
      (SplitAxis.vertical, false) => SplitDirection.down,
    };
    return ClosedPanePlace(neighbor: neighbor, direction: direction);
  }

  /// The pane that takes focus after [paneId] closes: the one that took its
  /// space, or the first pane.
  String? neighborOf(String paneId) {
    final leaf = _leaf(paneId);
    final parent = leaf?.parent;
    if (leaf == null || parent == null) return null;
    final wasFirst = identical(parent.first, leaf);
    return wasFirst ? parent.second.leaves.first : parent.first.leaves.last;
  }

  /// The pane after (or before, with [step] -1) [paneId], wrapping around.
  String next(String paneId, {int step = 1}) {
    final all = panes;
    final i = all.indexOf(paneId);
    if (i < 0) return all.first;
    return all[((i + step) % all.length + all.length) % all.length];
  }

  /// Each pane's place in the unit square.
  Map<String, UnitRect> rects() {
    final out = <String, UnitRect>{};
    void walk(SplitNode node, UnitRect r) {
      switch (node) {
        case SplitLeaf():
          out[node.paneId] = r;
        case SplitBranch(axis: SplitAxis.horizontal):
          final w = r.width * node.ratio;
          walk(node.first, UnitRect(r.left, r.top, w, r.height));
          walk(node.second, UnitRect(r.left + w, r.top, r.width - w, r.height));
        case SplitBranch():
          final h = r.height * node.ratio;
          walk(node.first, UnitRect(r.left, r.top, r.width, h));
          walk(node.second, UnitRect(r.left, r.top + h, r.width, r.height - h));
      }
    }

    walk(_root, const UnitRect(0, 0, 1, 1));
    return out;
  }

  /// The pane you reach going [direction] from [paneId] (⌘⌥ + arrow): the
  /// nearest one on that side that overlaps it, or null at the edge.
  String? neighbor(String paneId, SplitDirection direction) {
    final all = rects();
    final from = all[paneId];
    if (from == null) return null;
    const eps = 1e-9;
    String? best;
    var bestScore = double.infinity;
    for (final MapEntry(key: id, value: r) in all.entries) {
      if (id == paneId) continue;
      final (gap, overlap, offset) = switch (direction) {
        SplitDirection.left => (
          from.left - r.right,
          _overlap(from.top, from.bottom, r.top, r.bottom),
          (r.centerY - from.centerY).abs(),
        ),
        SplitDirection.right => (
          r.left - from.right,
          _overlap(from.top, from.bottom, r.top, r.bottom),
          (r.centerY - from.centerY).abs(),
        ),
        SplitDirection.up => (
          from.top - r.bottom,
          _overlap(from.left, from.right, r.left, r.right),
          (r.centerX - from.centerX).abs(),
        ),
        SplitDirection.down => (
          r.top - from.bottom,
          _overlap(from.left, from.right, r.left, r.right),
          (r.centerX - from.centerX).abs(),
        ),
      };
      if (gap < -eps || overlap <= eps) continue;
      final score = gap * 1000 + offset;
      if (score < bestScore) {
        bestScore = score;
        best = id;
      }
    }
    return best;
  }

  static double _overlap(double a0, double a1, double b0, double b1) =>
      math.min(a1, b1) - math.max(a0, b0);

  /// Pushes the divider nearest [paneId] toward [direction] by [amount] of
  /// its split's size (⌘⌃ + arrow). Returns false when no divider runs that
  /// way.
  bool resize(String paneId, SplitDirection direction, {double amount = 0.05}) {
    SplitNode? node = _leaf(paneId);
    while (node != null) {
      final parent = node.parent;
      if (parent == null) return false;
      if (parent.axis == direction.axis) {
        final delta = direction.forward ? amount : -amount;
        parent.ratio = (parent.ratio + delta).clamp(minRatio, maxRatio);
        return true;
      }
      node = parent;
    }
    return false;
  }

  /// Gives every pane the same share along each run of splits (⌘⌃=).
  void equalize() {
    int weight(SplitNode node, SplitAxis axis) => switch (node) {
      SplitBranch(axis: final a) when a == axis =>
        weight(node.first, axis) + weight(node.second, axis),
      _ => 1,
    };
    void walk(SplitNode node) {
      if (node is! SplitBranch) return;
      final a = weight(node.first, node.axis);
      final b = weight(node.second, node.axis);
      node.ratio = a / (a + b);
      walk(node.first);
      walk(node.second);
    }

    walk(_root);
  }

  /// Saves the tree; [leafData] says what to keep for each pane (its folder).
  Map<String, Object?> toJson(Object? Function(String paneId) leafData) =>
      _root.toJson(leafData);

  /// Rebuilds a saved tree, asking [makePane] for a pane id for each saved
  /// leaf. Returns null if the data is not a tree.
  static SplitLayout? fromJson(
    Object? json,
    String Function(Object? leafData) makePane,
  ) {
    SplitNode? read(Object? j) {
      if (j is! Map) return null;
      if (j.containsKey('pane')) return SplitLeaf(makePane(j['pane']));
      final axis = SplitAxis.values.asNameMap()[j['axis']];
      final ratio = j['ratio'];
      if (axis == null) return null;
      final first = read(j['first']);
      if (first == null) return null;
      final second = read(j['second']);
      if (second == null) return null;
      return SplitBranch(
        axis,
        first,
        second,
        ratio: ratio is num
            ? ratio.toDouble().clamp(minRatio, maxRatio)
            : 0.5,
      );
    }

    final root = read(json);
    return root == null ? null : SplitLayout._(root);
  }
}
