import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import 'temae_palette.dart';

/// Bundled fonts (assets/fonts, SIL OFL).
const String kMonoFontFamily = 'JetBrainsMonoNL';
const List<String> kMonoFontFallback = ['ZenKakuGothicNew', 'Hiragino Sans'];
const String kUiFontFamily = 'ZenKakuGothicNew';
const List<String> kUiFontFallback = ['Hiragino Sans'];

const TerminalStyle kTerminalStyle = TerminalStyle(
  fontSize: 13,
  height: 1.35,
  fontFamily: kMonoFontFamily,
  fontFamilyFallback: kMonoFontFallback,
);

TextStyle monoStyle(Color color, {double fontSize = 12}) => TextStyle(
      fontFamily: kMonoFontFamily,
      fontFamilyFallback: kMonoFontFallback,
      fontSize: fontSize,
      color: color,
    );

ThemeData buildTemaeTheme(TemaePalette p) {
  final scheme = p.isDark ? ColorScheme.dark : ColorScheme.light;
  final base = ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    fontFamily: kUiFontFamily,
    fontFamilyFallback: kUiFontFallback,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    fontFamily: kUiFontFamily,
    fontFamilyFallback: kUiFontFallback,
    scaffoldBackgroundColor: p.background,
    colorScheme: scheme(
      primary: p.accentText,
      onPrimary: p.surface,
      secondary: p.accent,
      surface: p.surface,
      onSurface: p.text,
      outline: p.border,
    ),
    dividerColor: p.border,
    textTheme: base.textTheme.apply(bodyColor: p.text, displayColor: p.text),
    tooltipTheme: TooltipThemeData(
      textStyle: TextStyle(fontSize: 12, color: p.surface),
      decoration: BoxDecoration(
        color: p.textSecondary,
        borderRadius: BorderRadius.circular(6),
      ),
    ),
  );
}
