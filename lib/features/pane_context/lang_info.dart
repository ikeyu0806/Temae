import 'dart:io';

import 'package:path/path.dart' as p;

/// A language runtime a project uses, with the version your shell would run.
class LangInfo {
  const LangInfo({required this.name, this.version, this.pinned});

  final String name;

  /// What the shell's PATH resolves to right now (`node -v`, …).
  final String? version;

  /// What the project asks for (`.nvmrc`, `.tool-versions`, …), if anything.
  final String? pinned;

  /// The active version does not start with the pinned one.
  bool get mismatched =>
      version != null &&
      pinned != null &&
      !version!.startsWith(pinned!.replaceFirst(RegExp(r'^v'), ''));

  @override
  String toString() => '$name ${version ?? ''}'.trim();
}

/// How to recognise one language and ask for its version.
class LangSpec {
  const LangSpec({
    required this.name,
    required this.markers,
    required this.versionCommand,
    required this.versionPattern,
    this.pinFiles = const [],
    this.toolVersionsKey,
  });

  final String name;
  final List<String> markers;
  final List<String> versionCommand;
  final RegExp versionPattern;
  final List<String> pinFiles;
  final String? toolVersionsKey;
}

final List<LangSpec> kLangSpecs = [
  LangSpec(
    name: 'Flutter',
    markers: ['pubspec.yaml'],
    versionCommand: ['dart', '--version'],
    versionPattern: RegExp(r'(\d+\.\d+\.\d+)'),
    toolVersionsKey: 'flutter',
  ),
  LangSpec(
    name: 'Node',
    markers: ['package.json'],
    versionCommand: ['node', '--version'],
    versionPattern: RegExp(r'v?(\d+\.\d+\.\d+)'),
    pinFiles: ['.nvmrc', '.node-version'],
    toolVersionsKey: 'nodejs',
  ),
  LangSpec(
    name: 'Python',
    markers: ['pyproject.toml', 'requirements.txt', 'setup.py', 'Pipfile'],
    versionCommand: ['python3', '--version'],
    versionPattern: RegExp(r'(\d+\.\d+\.\d+)'),
    pinFiles: ['.python-version'],
    toolVersionsKey: 'python',
  ),
  LangSpec(
    name: 'Go',
    markers: ['go.mod'],
    versionCommand: ['go', 'version'],
    versionPattern: RegExp(r'go(\d+\.\d+(?:\.\d+)?)'),
    toolVersionsKey: 'golang',
  ),
  LangSpec(
    name: 'Ruby',
    markers: ['Gemfile'],
    versionCommand: ['ruby', '--version'],
    versionPattern: RegExp(r'(\d+\.\d+\.\d+)'),
    pinFiles: ['.ruby-version'],
    toolVersionsKey: 'ruby',
  ),
  LangSpec(
    name: 'Rust',
    markers: ['Cargo.toml'],
    versionCommand: ['rustc', '--version'],
    versionPattern: RegExp(r'(\d+\.\d+\.\d+)'),
    pinFiles: ['rust-toolchain'],
    toolVersionsKey: 'rust',
  ),
  LangSpec(
    name: 'Java',
    markers: ['pom.xml', 'build.gradle', 'build.gradle.kts'],
    versionCommand: ['java', '-version'],
    versionPattern: RegExp(r'version "?(\d+(?:\.\d+)*)'),
    pinFiles: ['.java-version'],
    toolVersionsKey: 'java',
  ),
  LangSpec(
    name: 'Swift',
    markers: ['Package.swift'],
    versionCommand: ['swift', '--version'],
    versionPattern: RegExp(r'Swift version (\d+\.\d+(?:\.\d+)?)'),
  ),
];

/// Finds the languages of the project around a folder.
class LangDetector {
  LangDetector({this.specs});

  final List<LangSpec>? specs;
  final Map<String, String?> _versionCache = {};

  /// Walks from [dir] up to [stopAt] (the repo root) or the home folder,
  /// collecting languages whose marker files appear on the way.
  Future<List<LangInfo>> detect(
    String dir, {
    String? stopAt,
    Map<String, String>? env,
  }) async {
    final found = <LangSpec, String>{}; // spec -> folder it was found in
    final home = (env ?? Platform.environment)['HOME'];
    var current = p.normalize(dir);
    while (true) {
      for (final spec in specs ?? kLangSpecs) {
        if (found.containsKey(spec)) continue;
        for (final marker in spec.markers) {
          if (await File(p.join(current, marker)).exists()) {
            found[spec] = current;
            break;
          }
        }
      }
      final parent = p.dirname(current);
      if (current == stopAt || current == home || parent == current) break;
      current = parent;
    }

    final result = <LangInfo>[];
    for (final MapEntry(key: spec, value: folder) in found.entries) {
      result.add(
        LangInfo(
          name: await _displayName(spec, folder),
          version: await _version(spec, folder, env),
          pinned: await _pinned(spec, folder, stopAt ?? folder),
        ),
      );
    }
    return result;
  }

  /// A pubspec without the Flutter SDK is a plain Dart package.
  Future<String> _displayName(LangSpec spec, String folder) async {
    if (spec.name != 'Flutter') return spec.name;
    try {
      final pubspec = await File(p.join(folder, 'pubspec.yaml')).readAsString();
      return RegExp(r'sdk:\s*flutter').hasMatch(pubspec) ? 'Flutter' : 'Dart';
    } on Object {
      return 'Dart';
    }
  }

  Future<String?> _version(
    LangSpec spec,
    String folder,
    Map<String, String>? env,
  ) async {
    final key = '${spec.name}|$folder|${env?['PATH']}';
    if (_versionCache.containsKey(key)) return _versionCache[key];
    String? version;
    try {
      final r = await Process.run(
        spec.versionCommand.first,
        spec.versionCommand.sublist(1),
        workingDirectory: folder,
        environment: env,
      ).timeout(const Duration(seconds: 4));
      if (r.exitCode == 0) {
        final text = '${r.stdout}\n${r.stderr}';
        version = spec.versionPattern.firstMatch(text)?.group(1);
      }
    } on Object {
      version = null;
    }
    return _versionCache[key] = version;
  }

  Future<String?> _pinned(LangSpec spec, String folder, String root) async {
    var current = folder;
    while (true) {
      for (final name in spec.pinFiles) {
        final f = File(p.join(current, name));
        if (await f.exists()) {
          final first = (await f.readAsString()).trim().split('\n').first;
          if (first.isNotEmpty) return first.trim();
        }
      }
      if (spec.toolVersionsKey != null) {
        final tv = File(p.join(current, '.tool-versions'));
        if (await tv.exists()) {
          final pin = parseToolVersions(
            await tv.readAsString(),
          )[spec.toolVersionsKey];
          if (pin != null) return pin;
        }
      }
      final parent = p.dirname(current);
      if (current == root || parent == current) return null;
      current = parent;
    }
  }

  /// Parses asdf / mise `.tool-versions`.
  static Map<String, String> parseToolVersions(String text) {
    final map = <String, String>{};
    for (final raw in text.split('\n')) {
      final line = raw.split('#').first.trim();
      final parts = line.split(RegExp(r'\s+'));
      if (parts.length >= 2) map[parts[0]] = parts[1];
    }
    return map;
  }
}
