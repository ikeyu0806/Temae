import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:temae/app/settings/temae_settings.dart';
import 'package:temae/shared/theme/temae_theme.dart';

void main() {
  test('text size stays in range and survives a restart', () async {
    final dir = await Directory.systemTemp.createTemp('temae-settings');
    addTearDown(() => dir.delete(recursive: true));
    final path = p.join(dir.path, 'settings.json');

    final settings = await TemaeSettings.load(path);
    expect(settings.fontSize, TemaeSettings.defaultFontSize);
    settings
      ..growFont()
      ..growFont()
      ..toggleSidebar();
    expect(settings.fontSize, 15);
    settings.fontSize = 100;
    expect(settings.fontSize, TemaeSettings.maxFontSize);
    settings.fontSize = 16.4;
    expect(settings.fontSize, 16);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final again = await TemaeSettings.load(path);
    expect(again.fontSize, 16);
    expect(again.sidebarVisible, isFalse);
    again.resetFont();
    expect(again.fontSize, TemaeSettings.defaultFontSize);
  });

  test('a broken settings file falls back to defaults', () async {
    final dir = await Directory.systemTemp.createTemp('temae-settings');
    addTearDown(() => dir.delete(recursive: true));
    final path = p.join(dir.path, 'settings.json');
    await File(path).writeAsString('{oops');
    final settings = await TemaeSettings.load(path);
    expect(settings.fontSize, TemaeSettings.defaultFontSize);
    expect(settings.sidebarVisible, isTrue);
  });

  test('tildePath', () {
    expect(tildePath('/Users/me', '/Users/me'), '~');
    expect(tildePath('/Users/me/work/app', '/Users/me'), '~/work/app');
    expect(tildePath('/Users/meow', '/Users/me'), '/Users/meow');
    expect(tildePath('/tmp', null), '/tmp');
  });
}
