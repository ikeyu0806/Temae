import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../shared/session/shell_state.dart';
import 'gcp_info.dart';
import 'git_info.dart';
import 'lang_info.dart';

/// What a pane's header shows: branch, languages and GCP login. Refreshed
/// when the folder or PATH changes and after every command.
class PaneContext extends ChangeNotifier {
  PaneContext(this.shell, {LangDetector? detector})
    : _detector = detector ?? LangDetector() {
    shell.addListener(_onShellChanged);
    _schedule();
  }

  final ShellState shell;
  final LangDetector _detector;

  GitInfo? git;
  List<LangInfo> langs = const [];
  GcpInfo? gcp;

  String? _lastCwd;
  String? _lastPath;
  int _lastHistoryLength = 0;
  bool _lastRunning = false;
  Timer? _debounce;
  int _generation = 0;
  bool _disposed = false;

  void _onShellChanged() {
    final last = shell.last;
    final running = last?.isRunning ?? false;
    final changed =
        shell.cwd != _lastCwd ||
        shell.path != _lastPath ||
        shell.history.length != _lastHistoryLength ||
        running != _lastRunning;
    _lastHistoryLength = shell.history.length;
    _lastRunning = running;
    // Refresh when a command finishes, not when one starts.
    if (changed && !running) _schedule();
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), refresh);
  }

  Map<String, String> get _env {
    final env = Map<String, String>.of(Platform.environment);
    final path = shell.path;
    if (path != null) env['PATH'] = path;
    return env;
  }

  Future<void> refresh() async {
    final generation = ++_generation;
    final cwd = shell.cwd ?? Platform.environment['HOME'] ?? '/';
    final env = _env;
    final dirChanged = cwd != _lastCwd || shell.path != _lastPath;
    _lastCwd = cwd;
    _lastPath = shell.path;

    final results = await Future.wait([
      GitInfo.load(cwd, env: env),
      GcpInfo.load(env: env),
      _repoRoot(cwd, env),
    ]);
    if (_disposed || generation != _generation) return;
    git = results[0] as GitInfo?;
    gcp = results[1] as GcpInfo?;
    notifyListeners();

    if (dirChanged) {
      final found = await _detector.detect(
        cwd,
        stopAt: results[2] as String?,
        env: env,
      );
      if (_disposed || generation != _generation) return;
      langs = found;
      notifyListeners();
    }
  }

  static Future<String?> _repoRoot(String dir, Map<String, String> env) async {
    try {
      final r = await Process.run(
        'git',
        ['rev-parse', '--show-toplevel'],
        workingDirectory: dir,
        environment: env,
      ).timeout(const Duration(seconds: 3));
      return r.exitCode == 0 ? (r.stdout as String).trim() : null;
    } on Object {
      return null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    shell.removeListener(_onShellChanged);
    super.dispose();
  }
}
