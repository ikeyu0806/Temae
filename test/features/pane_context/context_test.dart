import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:temae/features/pane_context/gcp_info.dart';
import 'package:temae/features/pane_context/git_info.dart';
import 'package:temae/features/pane_context/lang_info.dart';
import 'package:temae/features/terminal/widgets/command_footer.dart';

void main() {
  group('GitInfo.parse', () {
    test('reads branch, changes and ahead/behind', () {
      final info = GitInfo.parse('''
# branch.oid 47adfb8aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
# branch.head feat/login
# branch.upstream origin/feat/login
# branch.ab +2 -1
1 .M N... 100644 100644 100644 a b lib/a.dart
2 R. N... 100644 100644 100644 a b R100 lib/b.dart\tlib/c.dart
u UU N... 100644 100644 100644 100644 a b c lib/d.dart
? notes.md
''')!;
      expect(info.branch, 'feat/login');
      expect(info.changed, 2);
      expect(info.conflicts, 1);
      expect(info.untracked, 1);
      expect(info.ahead, 2);
      expect(info.behind, 1);
      expect(info.clean, isFalse);
    });

    test('shows a short hash when HEAD is detached', () {
      final info = GitInfo.parse(
        '# branch.oid 47adfb8abc\n'
        '# branch.head (detached)\n',
      )!;
      expect(info.detached, isTrue);
      expect(info.branch, '47adfb8');
    });

    test('returns null for output without a branch', () {
      expect(GitInfo.parse(''), isNull);
    });
  });

  group('GcpInfo', () {
    test('parses a gcloud configuration', () {
      final info = GcpInfo.parse('work', '''
[core]
account = you@example.com
project = shop-api-prod

[compute]
region = asia-northeast1
''');
      expect(info.account, 'you@example.com');
      expect(info.project, 'shop-api-prod');
      expect(info.region, 'asia-northeast1');
      expect(info.looksProduction, isTrue);
    });

    test('does not call every project production', () {
      for (final project in ['shop-api-dev', 'product-catalog', 'stg-1']) {
        expect(
          GcpInfo.parse('x', '[core]\nproject = $project').looksProduction,
          isFalse,
          reason: project,
        );
      }
    });

    test('loads the active configuration from CLOUDSDK_CONFIG', () async {
      final dir = await Directory.systemTemp.createTemp('gcloud');
      addTearDown(() => dir.delete(recursive: true));
      await File(p.join(dir.path, 'active_config')).writeAsString('work\n');
      await Directory(p.join(dir.path, 'configurations')).create();
      await File(p.join(dir.path, 'configurations', 'config_work'))
          .writeAsString('[core]\nproject = demo\naccount = a@b.c\n');
      final info = await GcpInfo.load(env: {'CLOUDSDK_CONFIG': dir.path});
      expect(info?.configName, 'work');
      expect(info?.project, 'demo');
    });
  });

  group('LangDetector', () {
    test('parses .tool-versions', () {
      expect(
        LangDetector.parseToolVersions('nodejs 22.1.0 # lts\npython 3.12'),
        {'nodejs': '22.1.0', 'python': '3.12'},
      );
    });

    test('finds markers up to the repo root and reads the pin', () async {
      final root = await Directory.systemTemp.createTemp('proj');
      addTearDown(() => root.delete(recursive: true));
      await File(p.join(root.path, 'package.json')).writeAsString('{}');
      await File(p.join(root.path, '.nvmrc')).writeAsString('v20\n');
      final sub = await Directory(p.join(root.path, 'src')).create();

      final langs = await LangDetector(
        specs: [
          LangSpec(
            name: 'Node',
            markers: ['package.json'],
            versionCommand: ['echo', 'v20.11.1'],
            versionPattern: RegExp(r'v?(\d+\.\d+\.\d+)'),
            pinFiles: ['.nvmrc'],
          ),
        ],
      ).detect(sub.path, stopAt: root.path);

      expect(langs.single.name, 'Node');
      expect(langs.single.version, '20.11.1');
      expect(langs.single.pinned, 'v20');
      expect(langs.single.mismatched, isFalse);
    });

    test('flags a version that does not match the pin', () {
      expect(
        const LangInfo(
          name: 'Node',
          version: '22.1.0',
          pinned: '20',
        ).mismatched,
        isTrue,
      );
    });
  });

  test('formatDuration', () {
    expect(formatDuration(const Duration(milliseconds: 420)), '0.4s');
    expect(formatDuration(const Duration(milliseconds: 12100)), '12.1s');
    expect(formatDuration(const Duration(minutes: 3, seconds: 5)), '3m 05s');
    expect(formatDuration(const Duration(hours: 1, minutes: 2)), '1h 02m');
  });
}
