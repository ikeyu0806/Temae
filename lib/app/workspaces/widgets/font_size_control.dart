import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/temae_palette.dart';
import '../../../shared/theme/temae_theme.dart';
import '../../settings/temae_settings.dart';

/// 文字 [あ] 13 [あ]: change the terminal's text size at any time.
class FontSizeControl extends StatelessWidget {
  const FontSizeControl({super.key, required this.settings, required this.pal});

  final TemaeSettings settings;
  final TemaePalette pal;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final size = settings.fontSize;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 12),
          child: Row(
            children: [
              Text('文字', style: minchoStyle(pal.textSecondary, fontSize: 12)),
              const SizedBox(width: 6),
              _SizeButton(
                pal: pal,
                glyphSize: 11,
                tooltip: '小さく（⌘−）',
                onTap: size > TemaeSettings.minFontSize
                    ? settings.shrinkFont
                    : null,
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 2,
                    activeTrackColor: pal.accent,
                    inactiveTrackColor: pal.border,
                    thumbColor: pal.ink,
                    overlayShape: SliderComponentShape.noOverlay,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                  ),
                  child: Slider(
                    value: size,
                    min: TemaeSettings.minFontSize,
                    max: TemaeSettings.maxFontSize,
                    divisions:
                        (TemaeSettings.maxFontSize - TemaeSettings.minFontSize)
                            .round(),
                    onChanged: (v) => settings.fontSize = v,
                  ),
                ),
              ),
              _SizeButton(
                pal: pal,
                glyphSize: 16,
                tooltip: '大きく（⌘＋）',
                onTap: size < TemaeSettings.maxFontSize
                    ? settings.growFont
                    : null,
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: 'クリックで標準に戻す（⌘0）',
                child: InkWell(
                  onTap: settings.resetFont,
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    width: 24,
                    child: Text(
                      size.round().toString(),
                      textAlign: TextAlign.center,
                      style: monoStyle(pal.textSecondary, fontSize: 11),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SizeButton extends StatelessWidget {
  const _SizeButton({
    required this.pal,
    required this.glyphSize,
    required this.tooltip,
    required this.onTap,
  });

  final TemaePalette pal;
  final double glyphSize;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: 24,
          height: 24,
          child: Center(
            child: Text(
              'あ',
              style: minchoStyle(
                onTap == null ? pal.border : pal.ink,
                fontSize: glyphSize,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
