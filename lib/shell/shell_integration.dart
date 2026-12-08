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
  ShellIntegration({String? supportDir})
      : dir = supportDir ??
            p.join(Platform.environment['HOME'] ?? '/tmp', 'Library',
                'Application Support', 'dev.ikeyu.temae', 'shell', 'zsh');

  final String dir;

  /// Writes the integration files. Cheap, so it runs on every launch to keep
  /// them in step with the app version.
  void install() {
    Directory(dir).createSync(recursive: true);
    File(p.join(dir, '.zshenv')).writeAsStringSync(zshenv);
    File(p.join(dir, 'temae.zsh')).writeAsStringSync(temaeZsh);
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
  precmd_functions=(_temae_precmd ${precmd_functions:#_temae_precmd})
  add-zsh-hook preexec _temae_preexec
  _temae_precmd
}

autoload -Uz add-zsh-hook
add-zsh-hook precmd _temae_install
''';
}
