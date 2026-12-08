import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Adds Temae's hooks to Claude Code's user settings, so Claude Code tells
/// Temae when it needs you (Notification), finishes (Stop) or starts working
/// (UserPromptSubmit, PostToolUse).
///
/// Only runs when you press the button in Temae. Your other settings and
/// hooks are kept, and a backup is written first. The hook command does
/// nothing outside Temae, so it is safe in other terminals.
class ClaudeHooks {
  ClaudeHooks({required this.cliPath, String? settingsPath})
    : settingsPath =
          settingsPath ??
          p.join(
            Platform.environment['HOME'] ?? '',
            '.claude',
            'settings.json',
          );

  final String cliPath;
  final String settingsPath;

  static const List<String> events = [
    'Notification',
    'Stop',
    'UserPromptSubmit',
    'PostToolUse',
    'SessionEnd',
  ];

  /// Marks our hook so it can be found again; the CLI path contains it.
  static const String marker = 'dev.ikeyu.temae';

  String get command => '"$cliPath" hook claude';

  Future<bool> isInstalled() async {
    final settings = await _read();
    return settings != null && hasHooks(settings);
  }

  /// Adds the hooks. Throws [FormatException] if the settings file is not
  /// plain JSON, rather than risk rewriting it wrongly.
  Future<void> install() async {
    final file = File(settingsPath);
    Map<String, dynamic> settings = {};
    if (await file.exists()) {
      final text = await file.readAsString();
      if (text.trim().isNotEmpty) {
        final decoded = jsonDecode(text);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('settings.json is not a JSON object');
        }
        settings = decoded;
      }
      await File('$settingsPath.temae-backup').writeAsString(text);
    } else {
      await file.parent.create(recursive: true);
    }
    addHooks(settings, command);
    await file.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(settings)}\n',
    );
  }

  Future<Map<String, dynamic>?> _read() async {
    try {
      final decoded = jsonDecode(await File(settingsPath).readAsString());
      return decoded is Map<String, dynamic> ? decoded : null;
    } on Object {
      return null;
    }
  }

  /// Whether every event has a Temae hook.
  static bool hasHooks(Map<String, dynamic> settings) {
    final hooks = settings['hooks'];
    if (hooks is! Map) return false;
    return events.every((e) => _hasOurs(hooks[e]));
  }

  /// Adds a Temae hook to each event that lacks one. Idempotent.
  static void addHooks(Map<String, dynamic> settings, String command) {
    final hooks = settings['hooks'] is Map
        ? Map<String, dynamic>.from(settings['hooks'] as Map)
        : <String, dynamic>{};
    for (final event in events) {
      final groups = hooks[event] is List
          ? List<dynamic>.from(hooks[event] as List)
          : <dynamic>[];
      if (!_hasOurs(groups)) {
        groups.add({
          'hooks': [
            {'type': 'command', 'command': command, 'timeout': 5},
          ],
        });
      }
      hooks[event] = groups;
    }
    settings['hooks'] = hooks;
  }

  static bool _hasOurs(Object? groups) {
    if (groups is! List) return false;
    for (final group in groups) {
      if (group is! Map) continue;
      final list = group['hooks'];
      if (list is! List) continue;
      for (final hook in list) {
        if (hook is Map &&
            (hook['command'] as String? ?? '').contains(marker)) {
          return true;
        }
      }
    }
    return false;
  }
}
