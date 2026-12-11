import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:temae/features/terminal/shell_integration.dart';

/// Renders Temae's built-in prompt in [cwd] with zsh and returns it without
/// colors.
Future<String> _prompt(
  String script,
  String cwd, {
  int status = 0,
  int took = 0,
  Map<String, String> env = const {},
}) async {
  final result = await Process.run(
    '/bin/zsh',
    [
      '-f',
      '-c',
      'source "\$1"; _temae_status=$status; _temae_build_prompt $took; '
          r'print -rP -- "$_temae_ps1"',
      'zsh',
      script,
    ],
    workingDirectory: cwd,
    environment: {'TERM': 'xterm-256color', ...env},
  );
  expect(result.stderr, '');
  return (result.stdout as String).replaceAll(RegExp(r'\x1b\[[0-9;]*m'), '');
}

void main() {
  late Directory tmp;
  late String script;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('temae-prompt');
    script = p.join(tmp.path, 'temae.zsh');
    await File(script).writeAsString(ShellIntegration.temaeZsh);
  });
  tearDown(() => tmp.delete(recursive: true));

  test(
    'shows folder, branch, status, package, gcloud and time taken',
    () async {
      final repo = Directory(p.join(tmp.path, 'tea-room'))..createSync();
      Future<void> git(List<String> args) =>
          Process.run('git', args, workingDirectory: repo.path);
      await git(['init', '-q', '-b', 'matcha']);
      await File(p.join(repo.path, 'package.json'))
          .writeAsString('{"name": "t", "version": "1.2.3"}');
      final gcloud = Directory(p.join(tmp.path, 'gcloud', 'configurations'))
        ..createSync(recursive: true);
      await File(p.join(gcloud.parent.path, 'active_config'))
          .writeAsString('w');
      await File(p.join(gcloud.path, 'config_w'))
          .writeAsString('[core]\naccount = me@example.com\nproject = p\n');
      final sub = Directory(p.join(repo.path, 'a', 'b', 'c'))
        ..createSync(recursive: true);

      final top = await _prompt(
        script,
        repo.path,
        status: 1,
        took: 75,
        env: {'CLOUDSDK_CONFIG': gcloud.parent.path, 'PATH': '/usr/bin:/bin'},
      );
      final lines = top.split('\n');
      expect(lines[0], '');
      expect(
        lines[1],
        'tea-room on \ue0a0 matcha [?] is 📦 v1.2.3 on ☁️  me@example.com took 1m15s',
      );
      expect(lines[2], '❯ ');

      final deep = await _prompt(
        script,
        sub.path,
        env: {'CLOUDSDK_CONFIG': p.join(tmp.path, 'none')},
      );
      expect(deep.split('\n')[1], 'a/b/c on \ue0a0 matcha [?] ');
    },
  );

  test('outside a repository: the last three folders', () async {
    final out = await _prompt(
      script,
      tmp.path,
      env: {'CLOUDSDK_CONFIG': p.join(tmp.path, 'none')},
    );
    final parts = p.split(tmp.path);
    expect(
      out.split('\n')[1],
      '${p.joinAll(parts.sublist(parts.length - 3))} ',
    );
  });
}
