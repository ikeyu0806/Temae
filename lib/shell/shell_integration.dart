import 'dart:io';

import 'package:path/path.dart' as p;

/// Installs Temae's zsh integration and builds the environment that loads it.
///
/// The user's own dotfiles are never edited. Temae points `ZDOTDIR` at its
/// own folder, whose `.zshenv` puts the user's `ZDOTDIR` back, runs their
/// `.zshenv`, then loads `temae.zsh`. zsh goes on to read the user's
/// `.zprofile` and `.zshrc` as usual.
///
/// `temae.zsh` reports to the terminal with OSC sequences:
/// - `OSC 133 ; A` prompt shown, `C` command started, `D ; <exit>` finished
/// - `OSC 7 ; file://host/path` current folder
/// - `OSC 7771 ; cmd ; <base64>` the command line about to run
/// - `OSC 7771 ; path ; <base64>` the shell's PATH, when it changes
class ShellIntegration {
  ShellIntegration({String? root, int? pid})
    : root =
          root ??
          p.join(
            Platform.environment['HOME'] ?? '/tmp',
            'Library',
            'Application Support',
            'dev.ikeyu.temae',
          ),
      _pid = pid ?? 0;

  /// Temae's folder in Application Support.
  final String root;
  final int _pid;

  /// The zsh integration (`.zshenv`, `temae.zsh`).
  String get dir => p.join(root, 'shell', 'zsh');

  /// Holds the `temae` command, added to each pane's PATH.
  String get binDir => p.join(root, 'bin');
  String get cliPath => p.join(binDir, 'temae');

  /// Where this app instance listens for `temae notify` and hooks.
  String get socketPath =>
      p.join(root, 'run', '${_pid == 0 ? pid : _pid}.sock');

  /// Writes the integration files and the `temae` command. Cheap, so it runs
  /// on every launch to keep them in step with the app version.
  void install() {
    Directory(dir).createSync(recursive: true);
    File(p.join(dir, '.zshenv')).writeAsStringSync(zshenv);
    File(p.join(dir, 'temae.zsh')).writeAsStringSync(temaeZsh);
    Directory(binDir).createSync(recursive: true);
    File(cliPath).writeAsStringSync(cliScript);
    Process.runSync('/bin/chmod', ['755', cliPath]);
    _removeStaleSockets();
  }

  /// Sockets are named after the app's pid; remove ones whose app is gone.
  void _removeStaleSockets() {
    final run = Directory(p.join(root, 'run'));
    if (!run.existsSync()) return;
    for (final f in run.listSync().whereType<File>()) {
      final id = int.tryParse(p.basenameWithoutExtension(f.path));
      if (id == null || id == pid) continue;
      final alive = Process.runSync('/bin/kill', ['-0', '$id']).exitCode == 0;
      if (!alive) {
        try {
          f.deleteSync();
        } on FileSystemException {
          // Someone else removed it.
        }
      }
    }
  }

  /// The environment for a new pane's shell.
  Map<String, String> environment({
    required String paneId,
    Map<String, String>? base,
  }) {
    final env = Map<String, String>.of(base ?? Platform.environment);
    final userZdotdir = env['ZDOTDIR'];
    if (userZdotdir != null) env['TEMAE_ORIG_ZDOTDIR'] = userZdotdir;
    env
      ..['ZDOTDIR'] = dir
      ..['TEMAE_SHELL_DIR'] = dir
      ..['TEMAE_BIN_DIR'] = binDir
      ..['TEMAE_SOCKET'] = socketPath
      ..['TEMAE_PANE_ID'] = paneId
      ..['TERM'] = 'xterm-256color'
      ..['COLORTERM'] = 'truecolor'
      ..['TERM_PROGRAM'] = 'Temae'
      ..putIfAbsent('LANG', () => 'ja_JP.UTF-8');
    return env;
  }

  static const String zshenv = r'''
# Temae: put the user's ZDOTDIR back, run their .zshenv, then load Temae.
if [[ -n "${TEMAE_ORIG_ZDOTDIR+x}" ]]; then
  ZDOTDIR="$TEMAE_ORIG_ZDOTDIR"
  unset TEMAE_ORIG_ZDOTDIR
else
  unset ZDOTDIR
fi
{
  _temae_file="${ZDOTDIR-$HOME}/.zshenv"
  [[ ! -r "$_temae_file" ]] || builtin source -- "$_temae_file"
} always {
  if [[ -o interactive && -r "${TEMAE_SHELL_DIR}/temae.zsh" ]]; then
    builtin source -- "${TEMAE_SHELL_DIR}/temae.zsh"
  fi
  builtin unset _temae_file
}
''';

  static const String temaeZsh = r'''
# Temae shell integration (zsh). Reports prompts, commands, exit codes and
# the current folder to Temae with OSC sequences.
[[ -n "${_TEMAE_LOADED-}" ]] && return
typeset -g _TEMAE_LOADED=1
typeset -gi _temae_running=0
typeset -g _temae_last_path=""

_temae_b64() { builtin print -rn -- "$1" | /usr/bin/base64 | /usr/bin/tr -d '\n' }

_temae_precmd() {
  local ret=$?
  if (( _temae_running )); then
    builtin printf '\e]133;D;%s\a' "$ret"
    _temae_running=0
  fi
  builtin printf '\e]7;file://%s%s\a' "${HOST}" "${PWD// /%20}"
  if [[ "$PATH" != "$_temae_last_path" ]]; then
    _temae_last_path="$PATH"
    builtin printf '\e]7771;path;%s\a' "$(_temae_b64 "$PATH")"
  fi
  builtin printf '\e]133;A\a'
}

_temae_preexec() {
  _temae_running=1
  builtin printf '\e]7771;cmd;%s\a' "$(_temae_b64 "$1")"
  builtin printf '\e]133;C\a'
}

# Install on the first prompt, after the user's .zshrc has run, and put
# _temae_precmd first so $? still holds the command's exit status.
_temae_install() {
  add-zsh-hook -d precmd _temae_install
  # Make the `temae` command available, after .zshrc may have set PATH.
  [[ -n "${TEMAE_BIN_DIR-}" && ${path[(Ie)$TEMAE_BIN_DIR]} -eq 0 ]] && path+=("$TEMAE_BIN_DIR")
  precmd_functions=(_temae_precmd ${precmd_functions:#_temae_precmd})
  add-zsh-hook preexec _temae_preexec
  _temae_precmd
}

autoload -Uz add-zsh-hook
add-zsh-hook precmd _temae_install
''';

  /// The `temae` command. It stays silent outside Temae, so hooks that call
  /// it are safe in any terminal.
  static const String cliScript = r'''
#!/bin/zsh
# temae: tell the Temae app about this pane.
#
#   temae notify [--kind ask|done|working|clear] [--title NAME] MESSAGE
#   temae hook claude      (Claude Code hook: reads the hook JSON on stdin)
emulate -L zsh

_b64() { builtin print -rn -- "$1" | /usr/bin/base64 | /usr/bin/tr -d '\n' }

_send() {
  [[ -n "${TEMAE_SOCKET-}" && -S "$TEMAE_SOCKET" && -n "${TEMAE_PANE_ID-}" ]] || return 0
  local msg="" k v
  for k v in v 1 pane "$TEMAE_PANE_ID" "$@"; do
    msg+="$k=$(_b64 "$v")"$'\n'
  done
  msg+=$'end\n'
  builtin print -rn -- "$msg" | /usr/bin/nc -U -w 2 "$TEMAE_SOCKET" >/dev/null 2>&1
  return 0
}

case "${1-}" in
  notify)
    shift
    kind=ask title=""
    while (( $# )); do
      case "$1" in
        --kind) kind="$2"; shift 2 ;;
        --title) title="$2"; shift 2 ;;
        --) shift; break ;;
        *) break ;;
      esac
    done
    _send event notify kind "$kind" title "$title" body "$*"
    ;;
  hook)
    payload=""
    payload="$(/bin/cat)"
    _send event hook source "${2-}" payload "$payload"
    ;;
  *)
    builtin print -u2 "usage: temae notify [--kind ask|done|working|clear] [--title NAME] MESSAGE"
    builtin print -u2 "       temae hook claude"
    exit 2
    ;;
esac
exit 0
''';
}
