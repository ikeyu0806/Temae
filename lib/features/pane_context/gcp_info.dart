import 'dart:io';

import 'package:path/path.dart' as p;

/// The active gcloud configuration. Read straight from gcloud's files,
/// because running `gcloud` takes about a second.
class GcpInfo {
  const GcpInfo({
    required this.configName,
    this.account,
    this.project,
    this.region,
  });

  final String configName;
  final String? account;
  final String? project;
  final String? region;

  static final RegExp _prodPattern = RegExp(
    r'(^|[-_.])(prod|prd|production|live)([-_.]|$)',
  );

  /// Whether the project looks like production, so the header can warn.
  bool get looksProduction =>
      project != null && _prodPattern.hasMatch(project!.toLowerCase());

  /// Parses a gcloud `configurations/config_<name>` file (INI).
  static GcpInfo parse(String configName, String ini) {
    String? section;
    final values = <String, String>{};
    for (final raw in ini.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#') || line.startsWith(';')) {
        continue;
      }
      if (line.startsWith('[') && line.endsWith(']')) {
        section = line.substring(1, line.length - 1).trim();
        continue;
      }
      final eq = line.indexOf('=');
      if (eq < 0 || section == null) continue;
      values['$section.${line.substring(0, eq).trim()}'] = line
          .substring(eq + 1)
          .trim();
    }
    return GcpInfo(
      configName: configName,
      account: values['core.account'],
      project: values['core.project'],
      region: values['compute.region'],
    );
  }

  /// Reads the active configuration, or null if gcloud is not set up.
  static Future<GcpInfo?> load({Map<String, String>? env}) async {
    final e = env ?? Platform.environment;
    final dir =
        e['CLOUDSDK_CONFIG'] ?? p.join(e['HOME'] ?? '', '.config', 'gcloud');
    try {
      var name = e['CLOUDSDK_ACTIVE_CONFIG_NAME'];
      if (name == null || name.isEmpty) {
        final active = File(p.join(dir, 'active_config'));
        name = await active.exists()
            ? (await active.readAsString()).trim()
            : 'default';
      }
      final file = File(p.join(dir, 'configurations', 'config_$name'));
      if (!await file.exists()) return null;
      final info = parse(name, await file.readAsString());
      if (info.account == null && info.project == null) return null;
      return info;
    } on Object {
      return null;
    }
  }
}
