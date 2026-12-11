import 'package:flutter_test/flutter_test.dart';
import 'package:temae/app/workspaces/split_layout.dart';

void main() {
  test('splits right and down, in reading order', () {
    final l = SplitLayout('a')
      ..split('a', 'b', SplitDirection.right)
      ..split('b', 'c', SplitDirection.down);
    expect(l.panes, ['a', 'b', 'c']);
    final r = l.rects();
    expect(r['a']!.width, 0.5);
    expect(r['c']!.top, 0.5);
    expect(l.next('c'), 'a');
    expect(l.next('a', step: -1), 'c');
  });

  test('moves focus by direction', () {
    final l = SplitLayout('a')
      ..split('a', 'b', SplitDirection.right)
      ..split('b', 'c', SplitDirection.down);
    expect(l.neighbor('a', SplitDirection.right), 'b');
    expect(l.neighbor('c', SplitDirection.left), 'a');
    expect(l.neighbor('c', SplitDirection.up), 'b');
    expect(l.neighbor('a', SplitDirection.left), isNull);
  });

  test('removing a pane gives its space to the sibling', () {
    final l = SplitLayout('a')
      ..split('a', 'b', SplitDirection.right)
      ..split('b', 'c', SplitDirection.down);
    final place = l.remove('c');
    expect(place!.neighbor, 'b');
    expect(place.direction, SplitDirection.down);
    expect(l.panes, ['a', 'b']);
    expect(l.remove('a')!.direction, SplitDirection.left);
    expect(l.remove('b'), isNull);
    expect(l.panes, ['b']);
  });

  test('resize clamps and equalize shares evenly', () {
    final l = SplitLayout('a')
      ..split('a', 'b', SplitDirection.right)
      ..split('b', 'c', SplitDirection.right);
    expect(l.resize('a', SplitDirection.up), isFalse);
    for (var i = 0; i < 30; i++) {
      l.resize('a', SplitDirection.right);
    }
    expect((l.root as SplitBranch).ratio, SplitLayout.maxRatio);
    l.equalize();
    final r = l.rects();
    for (final id in ['a', 'b', 'c']) {
      expect(r[id]!.width, closeTo(1 / 3, 1e-9));
    }
  });

  test('saves and restores the tree', () {
    final l = SplitLayout('a')
      ..split('a', 'b', SplitDirection.down)
      ..resize('a', SplitDirection.down);
    final json = l.toJson((id) => '/tmp/$id');
    var n = 0;
    final again = SplitLayout.fromJson(json, (cwd) => 'p${n++}:$cwd')!;
    expect(again.panes, ['p0:/tmp/a', 'p1:/tmp/b']);
    expect((again.root as SplitBranch).ratio, closeTo(0.55, 1e-9));
    expect(SplitLayout.fromJson({'axis': 'x'}, (_) => ''), isNull);
  });
}
