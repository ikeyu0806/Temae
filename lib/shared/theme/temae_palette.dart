import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

/// Temae's colors. They follow Chanoma's palette (生成り・木肌・抹茶) so the
/// two apps feel like one family. [day] and [night] follow the system.
class TemaePalette {
  const TemaePalette({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.border,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.accentText,
    required this.success,
    required this.failure,
    required this.failureBg,
    required this.warning,
    required this.warningBg,
    required this.selection,
    required this.ansi,
    required this.paper,
    required this.fiber,
    required this.ink,
    required this.seat,
  });

  /// 和紙: the window behind everything, with faint fibers.
  final Color paper;
  final Color fiber;

  /// 墨: brush marks, the brand, the selected workspace's rule.
  final Color ink;

  /// The selected workspace (席) in the sidebar.
  final Color seat;

  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color border;
  final Color text;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color accentText;

  /// 抹茶: a command that finished with exit code 0.
  final Color success;

  /// 弁柄: a command that failed. Calm, but never easy to miss.
  final Color failure;
  final Color failureBg;

  /// 柿: something needs your eyes (a production project, an AI waiting).
  final Color warning;
  final Color warningBg;
  final Color selection;

  /// The 16 ANSI colors: black, red, green, yellow, blue, magenta, cyan,
  /// white, then the bright variants in the same order.
  final List<Color> ansi;

  static TemaePalette of(BuildContext context) =>
      MediaQuery.platformBrightnessOf(context) == Brightness.dark ? night : day;

  bool get isDark => brightness == Brightness.dark;

  TerminalTheme get terminalTheme => TerminalTheme(
    cursor: accentText,
    selection: selection,
    foreground: text,
    background: surface,
    black: ansi[0],
    red: ansi[1],
    green: ansi[2],
    yellow: ansi[3],
    blue: ansi[4],
    magenta: ansi[5],
    cyan: ansi[6],
    white: ansi[7],
    brightBlack: ansi[8],
    brightRed: ansi[9],
    brightGreen: ansi[10],
    brightYellow: ansi[11],
    brightBlue: ansi[12],
    brightMagenta: ansi[13],
    brightCyan: ansi[14],
    brightWhite: ansi[15],
    searchHitBackground: warningBg,
    searchHitBackgroundCurrent: warning,
    searchHitForeground: text,
  );

  static const TemaePalette day = TemaePalette(
    brightness: Brightness.light,
    paper: Color(0xFFEBE5D8),
    fiber: Color(0xFF8C7B60),
    ink: Color(0xFF2E2B26),
    seat: Color(0xFFF8F5EE),
    background: Color(0xFFE7E6E4),
    surface: Color(0xFFFAF7F0),
    border: Color(0xFFD9D0C0),
    text: Color(0xFF232A22),
    textSecondary: Color(0xFF524F49),
    textMuted: Color(0xFF85827B),
    accent: Color(0xFF9AAA8C),
    accentSoft: Color(0xFFDDE4D5),
    accentText: Color(0xFF33462C),
    success: Color(0xFF5E7A4C),
    failure: Color(0xFF9C4A35),
    failureBg: Color(0xFFF4E6E0),
    warning: Color(0xFFA0642B),
    warningBg: Color(0xFFF6EADB),
    selection: Color(0xFFEFE3CC),
    ansi: [
      Color(0xFF2E332C), // 墨
      Color(0xFF9C4A35), // 弁柄
      Color(0xFF4F6B3F), // 抹茶
      Color(0xFF94702C), // 黄土
      Color(0xFF3F5A73), // 藍
      Color(0xFF7A4E68), // 葡萄
      Color(0xFF3E6B66), // 青竹
      Color(0xFFB9B5AC),
      Color(0xFF85827B),
      Color(0xFFB4603F),
      Color(0xFF66864F),
      Color(0xFFAE8A3C),
      Color(0xFF55728C),
      Color(0xFF936580),
      Color(0xFF54847E),
      Color(0xFF524F49),
    ],
  );

  static const TemaePalette night = TemaePalette(
    brightness: Brightness.dark,
    paper: Color(0xFF191C18),
    fiber: Color(0xFFB8AE97),
    ink: Color(0xFFE6E1D3),
    seat: Color(0xFF2A2F28),
    background: Color(0xFF1E221D),
    surface: Color(0xFF262B25),
    border: Color(0xFF3A4138),
    text: Color(0xFFE3E6DC),
    textSecondary: Color(0xFFB4B8AC),
    textMuted: Color(0xFF8B9083),
    accent: Color(0xFF8FA27E),
    accentSoft: Color(0xFF34402F),
    accentText: Color(0xFFC9DDB6),
    success: Color(0xFFA9CB92),
    failure: Color(0xFFE09378),
    failureBg: Color(0xFF3D2620),
    warning: Color(0xFFE0A35C),
    warningBg: Color(0xFF3D2E1E),
    selection: Color(0xFF4A4333),
    ansi: [
      Color(0xFF2C322B),
      Color(0xFFE09378),
      Color(0xFFA9CB92),
      Color(0xFFD9B872),
      Color(0xFF8FAAC8),
      Color(0xFFC79BB8),
      Color(0xFF8CC1B9),
      Color(0xFFD5D8CE),
      Color(0xFF6E7468),
      Color(0xFFEFA88E),
      Color(0xFFBEDCA8),
      Color(0xFFE8CB8A),
      Color(0xFFA6BFDA),
      Color(0xFFD8B0CA),
      Color(0xFFA3D3CB),
      Color(0xFFF1F3EC),
    ],
  );
}
