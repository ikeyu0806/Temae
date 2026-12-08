import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

/// A match in the buffer: [line], and cells [start] to [end] (exclusive).
class SearchMatch {
  const SearchMatch(this.line, this.start, this.end);

  final int line;
  final int start;
  final int end;

  @override
  bool operator ==(Object other) =>
      other is SearchMatch &&
      other.line == line &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(line, start, end);

  @override
  String toString() => 'SearchMatch($line, $start, $end)';
}

/// Finds [query] in every line of [buffer], ignoring case, top to bottom.
/// Wide characters (日本語) take two cells, so columns are cells, not
/// string positions.
List<SearchMatch> searchBuffer(
  Buffer buffer,
  String query, {
  int limit = 2000,
}) {
  final out = <SearchMatch>[];
  if (query.isEmpty) return out;
  final needle = query.toLowerCase();
  for (var y = 0; y < buffer.height && out.length < limit; y++) {
    final line = buffer.lines[y];
    final text = StringBuffer();
    final cells = <int>[];
    for (var x = 0; x < line.length; x++) {
      if (line.getWidth(x) == 0) continue; // second half of a wide char
      final cp = line.getCodePoint(x);
      final s = cp == 0 ? ' ' : String.fromCharCode(cp);
      text.write(s);
      for (var i = 0; i < s.length; i++) {
        cells.add(x);
      }
    }
    final hay = text.toString().toLowerCase();
    if (hay.length != cells.length) continue; // case mapping changed length
    var from = 0;
    while (out.length < limit) {
      final i = hay.indexOf(needle, from);
      if (i < 0) break;
      final last = cells[i + needle.length - 1];
      out.add(SearchMatch(y, cells[i], last + line.getWidth(last)));
      from = i + needle.length;
    }
  }
  return out;
}

/// ⌘F in a pane: the query, its matches lit in the buffer, and which one
/// you are on (⌘G / ⌘⇧G).
class TerminalSearch extends ChangeNotifier {
  TerminalSearch(this.terminal, this.controller);

  final Terminal terminal;
  final TerminalController controller;

  /// Scrolls the view to a buffer line; set by the pane.
  void Function(int line)? onReveal;

  Color matchColor = const Color(0x55E0B050);
  Color currentColor = const Color(0xCCE09A30);

  bool _open = false;
  String _query = '';
  List<SearchMatch> _matches = const [];
  int _current = -1;
  final List<TerminalHighlight> _lit = [];

  /// Bumped each time ⌘F asks for the field, so it takes the focus again.
  final ValueNotifier<int> focusRequest = ValueNotifier(0);

  bool get isOpen => _open;
  String get query => _query;
  List<SearchMatch> get matches => _matches;
  int get current => _current;

  void open({String? query}) {
    _open = true;
    if (query != null && query.isNotEmpty) {
      update(query);
    } else {
      notifyListeners();
    }
    focusRequest.value++;
  }

  void close() {
    if (!_open) return;
    _open = false;
    _clearLit();
    _matches = const [];
    _current = -1;
    notifyListeners();
  }

  void update(String query) {
    _query = query;
    _search(keepNear: true);
  }

  void next() => _step(1);
  void previous() => _step(-1);

  void _step(int step) {
    if (_query.isEmpty) return;
    // The buffer may have changed since the last search.
    _search(keepNear: false);
    if (_matches.isEmpty) return;
    _current = _current < 0
        ? (step > 0 ? 0 : _matches.length - 1)
        : (_current + step) % _matches.length;
    if (_current < 0) _current += _matches.length;
    _paint();
  }

  void _search({required bool keepNear}) {
    final previous = _current >= 0 && _current < _matches.length
        ? _matches[_current]
        : null;
    _matches = searchBuffer(terminal.buffer, _query);
    if (_matches.isEmpty) {
      _current = -1;
    } else if (previous != null) {
      final same = _matches.indexOf(previous);
      _current = same >= 0
          ? same
          : _matches.indexWhere((m) => m.line >= previous.line);
      if (_current < 0) _current = _matches.length - 1;
    } else {
      // Start from the newest output, like a terminal user expects.
      _current = keepNear ? _matches.length - 1 : -1;
    }
    _paint();
  }

  void _paint() {
    _clearLit();
    final buffer = terminal.buffer;
    // Light the ones near the current match; thousands of highlights would
    // only slow painting.
    final from = (_current - 200).clamp(0, _matches.length);
    final to = (_current + 200).clamp(0, _matches.length);
    for (var i = from; i < to; i++) {
      final m = _matches[i];
      if (m.line >= buffer.height) continue;
      _lit.add(
        controller.highlight(
          p1: buffer.createAnchor(m.start, m.line),
          p2: buffer.createAnchor(m.end, m.line),
          color: i == _current ? currentColor : matchColor,
        ),
      );
    }
    if (_current >= 0) onReveal?.call(_matches[_current].line);
    notifyListeners();
  }

  void _clearLit() {
    for (final h in _lit) {
      h.p1.dispose();
      h.p2.dispose();
      h.dispose();
    }
    _lit.clear();
  }

  @override
  void dispose() {
    _clearLit();
    focusRequest.dispose();
    super.dispose();
  }
}
