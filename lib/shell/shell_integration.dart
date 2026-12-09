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
  local -i took=0
  if (( _temae_running )); then
    builtin printf '\e]133;D;%s\a' "$ret"
    _temae_running=0
    _temae_status=$ret
    (( _temae_started > 0 )) && (( took = EPOCHREALTIME - _temae_started ))
  fi
  (( _temae_prompt_on )) && _temae_build_prompt $took
  builtin printf '\e]7;file://%s%s\a' "${HOST}" "${PWD// /%20}"
  if [[ "$PATH" != "$_temae_last_path" ]]; then
    _temae_last_path="$PATH"
    builtin printf '\e]7771;path;%s\a' "$(_temae_b64 "$PATH")"
  fi
  builtin printf '\e]133;A\a'
}

_temae_preexec() {
  _temae_running=1
  _temae_started=${EPOCHREALTIME:-0}
  builtin printf '\e]7771;cmd;%s\a' "$(_temae_b64 "$1")"
  builtin printf '\e]133;C\a'
}

# ---- Prompt -------------------------------------------------------------
# Starship's default look, built in so Temae needs no starship: folder,
# git branch and status, package version, language versions, gcloud
# account, how long the command took, and ❯ in green or red. Runs only
# zsh builtins apart from one `git status`, and language versions are
# looked up again only when the folder or PATH changes.
# Put TEMAE_PROMPT=off in your .zshenv or .zshrc to keep your own prompt.
zmodload -F zsh/datetime p:EPOCHREALTIME 2>/dev/null
typeset -gi _temae_prompt_on=0 _temae_status=0
typeset -gF _temae_started=0
typeset -g _temae_ps1="" _temae_lang_key="" _temae_lang=""

_temae_pct() { REPLY="${1//\%/%%}" }

# The repository root above $PWD, found without starting git.
_temae_git_root() {
  local d="$PWD"
  while :; do
    if [[ -e "$d/.git" ]]; then REPLY="$d"; return 0; fi
    [[ "$d" == / || -z "$d" ]] && break
    d="${d:h}"
  done
  REPLY=""
  return 1
}

# Like starship: from the repository's own name inside one, ~ for home,
# and at most the last three folders.
_temae_dir() {
  local p
  if [[ -n "$1" ]]; then
    p="${1:t}${PWD#"$1"}"
  elif [[ "$PWD" == "$HOME" || "$PWD" == "$HOME"/* ]]; then
    p="~${PWD#"$HOME"}"
  else
    p="$PWD"
  fi
  local -a parts=("${(@s:/:)p}")
  parts=(${parts:#})
  (( ${#parts} > 3 )) && p="${(j:/:)parts[-3,-1]}"
  REPLY="${p:-/}"
}

_temae_git() {
  local out line head="" oid="" ab="" x y
  local -i ahead=0 behind=0 stash=0 staged=0 modified=0 deleted=0 renamed=0 untracked=0 conflicted=0
  out="$(command git --no-optional-locks status --porcelain=v2 --branch --show-stash 2>/dev/null)" || return 1
  for line in "${(@f)out}"; do
    case "$line" in
      ('# branch.head '*) head="${line#\# branch.head }" ;;
      ('# branch.oid '*) oid="${line#\# branch.oid }" ;;
      ('# branch.ab '*)
        ab="${line#\# branch.ab }"
        ahead="${${ab%% *}#+}"
        behind="${${ab##* }#-}" ;;
      ('# stash '*) stash="${line#\# stash }" ;;
      ([12]' '*)
        x="${line[3]}" y="${line[4]}"
        [[ "$x" == R ]] && (( renamed++ ))
        [[ "$x" != . && "$x" != R ]] && (( staged++ ))
        [[ "$y" == [MT] ]] && (( modified++ ))
        [[ "$x" == D || "$y" == D ]] && (( deleted++ )) ;;
      ('u '*) (( conflicted++ )) ;;
      ('? '*) (( untracked++ )) ;;
    esac
  done
  local name st=""
  if [[ "$head" == "(detached)" ]]; then
    name="(${oid[1,7]})"
  else
    name="$head"
  fi
  _temae_pct "$name"
  REPLY="on %B%F{magenta}"$'\xee\x82\xa0'" $REPLY%f%b "
  (( conflicted )) && st+="="
  (( stash )) && st+='$'
  (( deleted )) && st+="✘"
  (( renamed )) && st+="»"
  (( modified )) && st+="!"
  (( staged )) && st+="+"
  (( untracked )) && st+="?"
  if (( ahead && behind )); then st+="⇕"
  elif (( ahead )); then st+="⇡"
  elif (( behind )); then st+="⇣"
  fi
  [[ -n "$st" ]] && REPLY+="%B%F{red}[${st//\%/%%}]%f%b "
  return 0
}

# The project's own version, from the manifest in this folder.
_temae_package() {
  local v="" line
  if [[ -r package.json ]]; then
    [[ "$(<package.json)" =~ '"version"[[:space:]]*:[[:space:]]*"([^"]+)"' ]] && v="$match[1]"
  elif [[ -r pubspec.yaml ]]; then
    for line in "${(@f)$(<pubspec.yaml)}"; do
      [[ "$line" =~ '^version:[[:space:]]*([^[:space:]#]+)' ]] && { v="$match[1]"; break }
    done
  else
    local f
    for f in Cargo.toml pyproject.toml; do
      [[ -r "$f" ]] || continue
      for line in "${(@f)$(<$f)}"; do
        [[ "$line" =~ '^version[[:space:]]*=[[:space:]]*"([^"]+)"' ]] && { v="$match[1]"; break }
      done
      break
    done
  fi
  [[ -z "$v" ]] && return 1
  [[ "$v" == v* ]] || v="v$v"
  _temae_pct "$v"
  REPLY="is %B%F{208}📦 $REPLY%f%b "
}

# Language versions for the files in this folder. Slow to ask, so cached
# until the folder or PATH changes.
_temae_langs() {
  local key="$PWD|$PATH"
  [[ "$key" == "$_temae_lang_key" ]] && { REPLY="$_temae_lang"; return }
  local out="" v
  _temae_lang_add() {
    [[ -z "$3" ]] && return
    _temae_pct "$3"
    out+="via %B%F{$1}$2$REPLY%f%b "
  }
  if [[ -e package.json || -e .nvmrc || -e .node-version ]] && (( $+commands[node] )); then
    _temae_lang_add green "⬢ " "$(command node --version 2>/dev/null)"
  fi
  if [[ -e pubspec.yaml || -d .dart_tool ]] && (( $+commands[dart] )); then
    v="$(command dart --version 2>&1)"
    [[ "$v" =~ 'version: ([0-9][^ ]*)' ]] && _temae_lang_add blue "🎯 " "v$match[1]"
  fi
  if [[ -e pyproject.toml || -e requirements.txt || -e setup.py || -e Pipfile || -e .python-version ]] && (( $+commands[python3] )); then
    v="$(command python3 --version 2>&1)"
    _temae_lang_add yellow "🐍 " "v${v#Python }"
  fi
  if [[ -e go.mod ]] && (( $+commands[go] )); then
    v="$(command go version 2>/dev/null)"
    [[ "$v" =~ 'go([0-9][^ ]*)' ]] && _temae_lang_add cyan "🐹 " "v$match[1]"
  fi
  if [[ -e Gemfile || -e .ruby-version ]] && (( $+commands[ruby] )); then
    v="$(command ruby --version 2>/dev/null)"
    [[ "$v" =~ '^ruby ([0-9][^ p]*)' ]] && _temae_lang_add red "💎 " "v$match[1]"
  fi
  if [[ -e Cargo.toml ]] && (( $+commands[rustc] )); then
    v="$(command rustc --version 2>/dev/null)"
    [[ "$v" =~ '^rustc ([0-9][^ ]*)' ]] && _temae_lang_add red "🦀 " "v$match[1]"
  fi
  unfunction _temae_lang_add
  _temae_lang_key="$key" _temae_lang="$out"
  REPLY="$out"
}

# The active gcloud account, read from gcloud's own files.
_temae_gcloud() {
  local dir="${CLOUDSDK_CONFIG:-$HOME/.config/gcloud}" name="${CLOUDSDK_ACTIVE_CONFIG_NAME-}"
  if [[ -z "$name" ]]; then
    [[ -r "$dir/active_config" ]] || return 1
    name="$(<$dir/active_config)"
  fi
  local file="$dir/configurations/config_$name"
  [[ -r "$file" ]] || return 1
  local line section="" account="${CLOUDSDK_CORE_ACCOUNT-}" region=""
  for line in "${(@f)$(<$file)}"; do
    if [[ "$line" =~ '^\[(.+)\]' ]]; then section="$match[1]"; continue; fi
    [[ "$line" =~ '^([a-z_]+)[[:space:]]*=[[:space:]]*(.*)$' ]] || continue
    case "$section.$match[1]" in
      (core.account) [[ -z "$account" ]] && account="$match[2]" ;;
      (compute.region) region="$match[2]" ;;
    esac
  done
  [[ -z "$account" ]] && return 1
  _temae_pct "$account${region:+($region)}"
  REPLY="on %B%F{blue}☁️  $REPLY%f%b "
}

_temae_took() {
  local -i s=$1 d h m
  (( d = s / 86400, h = s % 86400 / 3600, m = s % 3600 / 60, s %= 60 ))
  REPLY=""
  (( d )) && REPLY+="${d}d"
  (( d || h )) && REPLY+="${h}h"
  (( d || h || m )) && REPLY+="${m}m"
  REPLY+="${s}s"
}

_temae_prompt_set() {
  setopt prompt_subst prompt_percent
  PROMPT='${_temae_ps1}'
  RPROMPT=''
  PROMPT2='%F{8}∙%f '
}

_temae_build_prompt() {
  local ps=$'\n' root=""
  if [[ -n "${SSH_CONNECTION-}" ]]; then
    ps+="%B%F{yellow}%n%f%b in %B%F{green}%m%f%b "
  fi
  _temae_git_root && root="$REPLY"
  _temae_dir "$root"; _temae_pct "$REPLY"
  ps+="%B%F{cyan}$REPLY%f%b "
  [[ -n "$root" ]] && _temae_git && ps+="$REPLY"
  _temae_package && ps+="$REPLY"
  _temae_langs; ps+="$REPLY"
  if [[ -n "${VIRTUAL_ENV-}" ]]; then
    _temae_pct "${VIRTUAL_ENV:t}"
    ps+="%F{yellow}($REPLY)%f "
  fi
  _temae_gcloud && ps+="$REPLY"
  if (( $1 >= 2 )); then
    _temae_took $1
    ps+="took %B%F{yellow}$REPLY%f%b"
  fi
  ps+=$'\n'"%(1j.%B%F{blue}✦%f%b .)"
  if (( _temae_status )); then
    ps+="%B%F{red}❯%f%b "
  else
    ps+="%B%F{green}❯%f%b "
  fi
  _temae_ps1="$ps"
}

# Install on the first prompt, after the user's .zshrc has run, and put
# _temae_precmd first so $? still holds the command's exit status.
_temae_install() {
  add-zsh-hook -d precmd _temae_install
  # Make the `temae` command available, after .zshrc may have set PATH.
  [[ -n "${TEMAE_BIN_DIR-}" && ${path[(Ie)$TEMAE_BIN_DIR]} -eq 0 ]] && path+=("$TEMAE_BIN_DIR")
  precmd_functions=(_temae_precmd ${precmd_functions:#_temae_precmd})
  add-zsh-hook preexec _temae_preexec
  if [[ "${TEMAE_PROMPT-on}" != off ]]; then
    # Starship's hooks would rewrite the prompt on every line; drop them,
    # and set the prompt again after any other precmd hook has run.
    local f
    for f in ${(M)precmd_functions:#*starship*}; do functions[$f]=':'; done
    precmd_functions=(${precmd_functions:#*starship*})
    preexec_functions=(${preexec_functions:#*starship*})
    precmd_functions+=(_temae_prompt_set)
    _temae_prompt_on=1
  fi
  _temae_precmd
  (( _temae_prompt_on )) && _temae_prompt_set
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
