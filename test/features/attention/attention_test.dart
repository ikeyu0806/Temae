import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:temae/shared/session/attention.dart';
import 'package:temae/features/attention/attention_server.dart';
import 'package:temae/features/attention/claude_hooks.dart';
import 'package:temae/features/attention/claude_setup.dart';
import 'package:temae/features/terminal/shell_integration.dart';

String b64(String s) => base64.encode(utf8.encode(s));

void main() {
  group('AttentionServer.eventFromFields', () {
    test('temae notify defaults to ask', () {
      final e = AttentionServer.eventFromFields({
        'pane': 'pane-1',
        'event': 'notify',
        'body': 'deploy を確認してください',
        'title': 'Codex',
      })!;
      expect(e.paneId, 'pane-1');
      expect(e.attention.kind, AttentionKind.ask);
      expect(e.attention.source, 'Codex');
      expect(e.attention.message, 'deploy を確認してください');
    });

    test('needs a pane', () {
      expect(
        AttentionServer.eventFromFields({'event': 'notify', 'body': 'x'}),
        isNull,
      );
    });

    test('parses key=base64 lines', () {
      expect(
        AttentionServer.parseFields(
          'pane=${b64('p')}\nbody=${b64('a=b')}\nbroken=!!\nend\n',
        ),
        {'pane': 'p', 'body': 'a=b'},
      );
    });
  });

  group('Claude Code hooks', () {
    Attention? map(Map<String, Object> json) =>
        AttentionServer.attentionFromClaudeHook(jsonEncode(json));

    test('Notification asks for you with Claude’s message', () {
      final a = map({
        'hook_event_name': 'Notification',
        'message': 'Claude needs your permission to use Bash',
      })!;
      expect(a.kind, AttentionKind.ask);
      expect(a.source, 'Claude Code');
      expect(a.message, 'Claude needs your permission to use Bash');
    });

    test('Stop is done, prompts and tools are working, SessionEnd clears', () {
      expect(map({'hook_event_name': 'Stop'})!.kind, AttentionKind.done);
      expect(
        map({'hook_event_name': 'UserPromptSubmit'})!.kind,
        AttentionKind.working,
      );
      expect(
        map({'hook_event_name': 'PostToolUse'})!.kind,
        AttentionKind.working,
      );
      expect(map({'hook_event_name': 'SessionEnd'})!.kind, AttentionKind.none);
      expect(map({'hook_event_name': 'PreCompact'}), isNull);
      expect(AttentionServer.attentionFromClaudeHook('not json'), isNull);
    });
  });

  test('the temae command reaches the app through the socket', () async {
    final root = await Directory.systemTemp.createTemp('temae');
    addTearDown(() => root.delete(recursive: true));
    final integration = ShellIntegration(root: root.path, pid: 7)..install();
    final server = AttentionServer(integration.socketPath);
    await server.start();
    addTearDown(server.close);

    final events = <AttentionEvent>[];
    final sub = server.events.listen(events.add);
    addTearDown(sub.cancel);

    final env = {
      'TEMAE_SOCKET': integration.socketPath,
      'TEMAE_PANE_ID': 'pane-9',
    };
    var r = await Process.run(integration.cliPath, [
      'notify',
      '--title',
      'Codex',
      '承認してください',
    ], environment: env);
    expect(r.exitCode, 0, reason: '${r.stderr}');

    final hook = await Process.start(integration.cliPath, [
      'hook',
      'claude',
    ], environment: env);
    hook.stdin.write(
      jsonEncode({'hook_event_name': 'Notification', 'message': 'Bash を実行'}),
    );
    await hook.stdin.close();
    expect(await hook.exitCode, 0);

    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(
      events.map((e) => (e.paneId, e.attention.source, e.attention.message)),
      [('pane-9', 'Codex', '承認してください'), ('pane-9', 'Claude Code', 'Bash を実行')],
    );

    // Outside Temae the command says nothing and succeeds.
    r = await Process.run(
      integration.cliPath,
      ['notify', 'x'],
      environment: {'TEMAE_SOCKET': '', 'TEMAE_PANE_ID': ''},
      includeParentEnvironment: false,
    );
    expect(r.exitCode, 0);
  });

  group('ClaudeHooks', () {
    const command = '"/x/dev.ikeyu.temae/bin/temae" hook claude';

    test('adds hooks once and keeps what was there', () {
      final settings = <String, dynamic>{
        'model': 'opus',
        'hooks': {
          'Stop': [
            {
              'hooks': [
                {'type': 'command', 'command': 'say done'},
              ],
            },
          ],
        },
      };
      expect(ClaudeHooks.hasHooks(settings), isFalse);
      ClaudeHooks.addHooks(settings, command);
      ClaudeHooks.addHooks(settings, command);
      expect(ClaudeHooks.hasHooks(settings), isTrue);
      expect(settings['model'], 'opus');
      final stop = settings['hooks']['Stop'] as List;
      expect(stop, hasLength(2));
      expect(jsonEncode(stop.first), contains('say done'));
      for (final event in ClaudeHooks.events) {
        expect(settings['hooks'][event], isNotEmpty, reason: event);
      }
    });

    test(
      'install writes a backup and refuses files that are not JSON',
      () async {
        final dir = await Directory.systemTemp.createTemp('claude');
        addTearDown(() => dir.delete(recursive: true));
        final path = p.join(dir.path, 'settings.json');
        await File(path).writeAsString('{"theme": "dark"}');
        final hooks = ClaudeHooks(
          cliPath: '/x/dev.ikeyu.temae/bin/temae',
          settingsPath: path,
        );
        expect(await hooks.isInstalled(), isFalse);
        await hooks.install();
        expect(await hooks.isInstalled(), isTrue);
        expect(
          await File('$path.temae-backup').readAsString(),
          '{"theme": "dark"}',
        );
        final saved = jsonDecode(await File(path).readAsString());
        expect(saved['theme'], 'dark');

        await File(path).writeAsString('// comment\n{}');
        expect(hooks.install(), throwsFormatException);
        expect(await File(path).readAsString(), '// comment\n{}');
      },
    );
  });

  test('ClaudeSetup.commandName', () {
    expect(ClaudeSetup.commandName('claude'), 'claude');
    expect(ClaudeSetup.commandName('  DEBUG=1 claude --resume'), 'claude');
    expect(ClaudeSetup.commandName('/opt/bin/claude'), 'claude');
    expect(ClaudeSetup.commandName('cd claude'), 'cd');
  });
}
