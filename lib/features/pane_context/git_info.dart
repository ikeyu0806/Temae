import 'dart:io';

/// The branch and working-tree state of the folder a pane is in.
class GitInfo {
  const GitInfo({
    required this.branch,
    this.detached = false,
    this.changed = 0,
    this.untracked = 0,
    this.conflicts = 0,
    this.ahead = 0,
    this.behind = 0,
  });

  final String branch;
  final bool detached;
  final int changed;
  final int untracked;
  final int conflicts;
  final int ahead;
  final int behind;

  bool get clean => changed == 0 && untracked == 0 && conflicts == 0;

  /// Parses `git status --porcelain=v2 --branch`.
  static GitInfo? parse(String output) {
    String? head;
    String? oid;
    var ahead = 0, behind = 0, changed = 0, untracked = 0, conflicts = 0;
    for (final line in output.split('\n')) {
      if (line.startsWith('# branch.head ')) {
        head = line.substring('# branch.head '.length).trim();
      } else if (line.startsWith('# branch.oid ')) {
        oid = line.substring('# branch.oid '.length).trim();
      } else if (line.startsWith('# branch.ab ')) {
        for (final part in line.substring('# branch.ab '.length).split(' ')) {
          final n = int.tryParse(part.substring(1)) ?? 0;
          if (part.startsWith('+')) ahead = n;
          if (part.startsWith('-')) behind = n;
        }
      } else if (line.startsWith('1 ') || line.startsWith('2 ')) {
        changed++;
      } else if (line.startsWith('u ')) {
        conflicts++;
      } else if (line.startsWith('? ')) {
        untracked++;
      }
    }
    if (head == null) return null;
    final detached = head == '(detached)';
    return GitInfo(
      branch: detached && oid != null && oid.length >= 7
          ? oid.substring(0, 7)
          : head,
      detached: detached,
      changed: changed,
      untracked: untracked,
      conflicts: conflicts,
      ahead: ahead,
      behind: behind,
    );
  }

  /// Reads git state for [dir], or null outside a repository.
  static Future<GitInfo?> load(String dir, {Map<String, String>? env}) async {
    try {
      final result = await Process.run(
        'git',
        ['--no-optional-locks', 'status', '--porcelain=v2', '--branch'],
        workingDirectory: dir,
        environment: env,
      ).timeout(const Duration(seconds: 3));
      if (result.exitCode != 0) return null;
      return parse(result.stdout as String);
    } on Object {
      return null;
    }
  }
}
