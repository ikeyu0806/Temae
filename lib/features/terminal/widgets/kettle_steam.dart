import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/temae_palette.dart';
import '../../../shared/theme/temae_theme.dart';
import 'command_footer.dart' show formatDuration;

/// Shown while a command runs: steam rises from the kettle, and an ensō
/// (円相) is brushed little by little, one full circle a minute.
///
/// Fades in after a moment, so quick commands don't flicker.
class RunningMark extends StatefulWidget {
  const RunningMark({super.key, required this.startedAt, this.size = 22});

  final DateTime startedAt;
  final double size;

  @override
  State<RunningMark> createState() => _RunningMarkState();
}

class _RunningMarkState extends State<RunningMark>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => setState(() {}))..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    final elapsed = DateTime.now().difference(widget.startedAt);
    final ms = elapsed.inMilliseconds;
    final appear = ((ms - 250) / 350).clamp(0.0, 1.0);
    return Opacity(
      opacity: appear,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: widget.size,
            child: CustomPaint(
              painter: EnsoSteamPainter(
                elapsed: elapsed,
                ink: pal.ink,
                steam: pal.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            formatDuration(elapsed),
            style: monoStyle(pal.textMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

/// The ensō for [elapsed] (one lap a minute, earlier laps left faint) with
/// two wisps of steam rising through its middle.
class EnsoSteamPainter extends CustomPainter {
  EnsoSteamPainter({
    required this.elapsed,
    required this.ink,
    required this.steam,
  });

  final Duration elapsed;
  final Color ink;
  final Color steam;

  static const _lap = 60000.0;

  @override
  void paint(Canvas canvas, Size size) {
    final ms = elapsed.inMilliseconds.toDouble();
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 2;
    final laps = (ms / _lap).floor();
    // Ease in so the first seconds already show a visible stroke.
    final t = math.pow((ms % _lap) / _lap, 0.8).toDouble();

    if (laps > 0) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = ink.withValues(alpha: math.min(0.18 + laps * 0.06, 0.4)),
      );
    }
    _brush(canvas, c, r, 0.04 + t * 0.92);
    _steam(canvas, size, ms);
  }

  /// A brush stroke from the top-left, clockwise: heavy where the brush
  /// lands, thinning and drying toward the tail.
  void _brush(Canvas canvas, Offset c, double r, double sweep) {
    const start = -math.pi * 0.62;
    const steps = 48;
    final n = math.max(2, (steps * sweep).ceil());
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < n; i++) {
      final a0 = start + 2 * math.pi * sweep * i / n;
      final a1 = start + 2 * math.pi * sweep * (i + 1) / n;
      final along = i / (steps - 1);
      paint
        ..strokeWidth = 2.6 - 1.6 * along
        ..color = ink.withValues(alpha: 0.85 - 0.35 * along);
      canvas.drawLine(
        c + Offset(math.cos(a0), math.sin(a0)) * r,
        c + Offset(math.cos(a1), math.sin(a1)) * r,
        paint,
      );
    }
  }

  void _steam(Canvas canvas, Size size, double ms) {
    for (var k = 0; k < 2; k++) {
      final phase = ((ms / 2400) + k * 0.5) % 1.0;
      final x0 = size.width / 2 + (k == 0 ? -2.0 : 2.5);
      final bottom = size.height * 0.78;
      final rise = size.height * 0.62;
      final path = Path();
      const segs = 10;
      for (var i = 0; i <= segs; i++) {
        final s = i / segs;
        final y = bottom - rise * (phase * 0.45 + s * 0.55);
        final x =
            x0 +
            math.sin((s + phase) * math.pi * 2 + k * 1.7) * 1.6 * (s + 0.3);
        i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      final fade = math.sin(phase * math.pi);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round
          ..color = steam.withValues(alpha: 0.75 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(EnsoSteamPainter old) =>
      old.elapsed != elapsed || old.ink != ink || old.steam != steam;
}
