import 'package:material_ui/material_ui.dart';

import 'claude_hooks.dart';

/// Whether to offer connecting Claude Code, and doing it when asked.
class ClaudeSetup extends ChangeNotifier {
  ClaudeSetup(this.hooks) {
    refresh();
  }

  final ClaudeHooks hooks;

  bool? installed;
  bool dismissed = false;
  String? error;

  Future<void> refresh() async {
    installed = await hooks.isInstalled();
    notifyListeners();
  }

  /// Offer the setup once you have run `claude` in a pane.
  bool shouldOffer(Iterable<String> commands) =>
      installed == false &&
      !dismissed &&
      commands.any((c) => commandName(c) == 'claude');

  Future<void> install() async {
    try {
      await hooks.install();
      error = null;
      installed = true;
    } on FormatException {
      error = '~/.claude/settings.json を読めなかったため、変更していません';
    } on Object catch (e) {
      error = '連携できませんでした: $e';
    }
    notifyListeners();
  }

  void dismiss() {
    dismissed = true;
    notifyListeners();
  }

  /// The program a command line runs, skipping `VAR=value` prefixes.
  static String commandName(String command) {
    for (final word in command.trim().split(RegExp(r'\s+'))) {
      if (word.isEmpty || RegExp(r'^[A-Za-z_][A-Za-z0-9_]*=').hasMatch(word)) {
        continue;
      }
      return word.split('/').last;
    }
    return '';
  }
}
