import 'package:flutter/foundation.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../shared/session/attention.dart';
import '../../../shared/theme/temae_palette.dart';

/// Shows a pane's attention in its header: a lit lantern (行灯) when an AI
/// waits for you, a matcha dot when it has finished, a faint pulse while it
/// works.
class AttentionBadge extends StatefulWidget {
  const AttentionBadge({super.key, required this.attention});

  final ValueListenable<Attention> attention;

  @override
  State<AttentionBadge> createState() => _AttentionBadgeState();
}

class _AttentionBadgeState extends State<AttentionBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void initState() {
    super.initState();
    widget.attention.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(AttentionBadge old) {
    super.didUpdateWidget(old);
    if (old.attention != widget.attention) {
      old.attention.removeListener(_sync);
      widget.attention.addListener(_sync);
      _sync();
    }
  }

  void _sync() {
    final kind = widget.attention.value.kind;
    final animate = kind == AttentionKind.ask || kind == AttentionKind.working;
    if (animate && !_glow.isAnimating) {
      _glow.repeat(reverse: true);
    } else if (!animate && _glow.isAnimating) {
      _glow.stop();
    }
  }

  @override
  void dispose() {
    widget.attention.removeListener(_sync);
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    return ValueListenableBuilder<Attention>(
      valueListenable: widget.attention,
      builder: (context, a, _) {
        if (a.kind == AttentionKind.none) return const SizedBox.shrink();

        final color = switch (a.kind) {
          AttentionKind.ask => pal.warning,
          AttentionKind.done => pal.success,
          _ => pal.textMuted,
        };
        final mark = switch (a.kind) {
          AttentionKind.ask => AnimatedBuilder(
            animation: _glow,
            builder: (context, _) => CustomPaint(
              size: const Size(12, 16),
              painter: LanternPainter(
                color: pal.warning,
                frame: pal.textSecondary,
                glow: Curves.easeInOut.transform(_glow.value),
              ),
            ),
          ),
          AttentionKind.working => FadeTransition(
            opacity: Tween(begin: 0.25, end: 1.0).animate(_glow),
            child: _Dot(color: color),
          ),
          _ => _Dot(color: color),
        };
        return Tooltip(
          message: [
            if (a.source.isNotEmpty) a.source,
            if (a.message.isNotEmpty) a.message,
            if (a.kind.wantsYou) 'このペインで何か入力すると消えます',
          ].join('\n'),
          child: Container(
            padding: const EdgeInsets.fromLTRB(7, 2, 9, 2),
            decoration: a.kind == AttentionKind.ask
                ? BoxDecoration(
                    color: pal.warningBg,
                    borderRadius: BorderRadius.circular(10),
                  )
                : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                mark,
                const SizedBox(width: 6),
                Text(
                  a.kind == AttentionKind.working && a.source.isNotEmpty
                      ? '${a.source} ${a.label}'
                      : a.label,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: color,
                    fontWeight: a.kind == AttentionKind.ask
                        ? FontWeight.w500
                        : null,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 7,
    height: 7,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// A small paper lantern: a warm body between two dark caps, with a halo
/// that breathes.
class LanternPainter extends CustomPainter {
  LanternPainter({required this.color, required this.frame, this.glow = 1});

  final Color color;
  final Color frame;
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final center = Offset(w / 2, h / 2);

    canvas.drawCircle(
      center,
      w * (0.75 + 0.15 * glow),
      Paint()
        ..color = color.withValues(alpha: 0.10 + 0.20 * glow)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );

    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.08, h * 0.18, w * 0.84, h * 0.64),
      Radius.circular(w * 0.38),
    );
    canvas.drawRRect(
      body,
      Paint()..color = Color.lerp(color, Colors.white, 0.15 * glow)!,
    );

    final rib = Paint()
      ..color = frame.withValues(alpha: 0.35)
      ..strokeWidth = 0.7;
    for (final t in [0.38, 0.5, 0.62]) {
      final y = h * t;
      final inset = w * (0.12 + 0.2 * math.pow((t - 0.5).abs() * 4, 2));
      canvas.drawLine(Offset(inset, y), Offset(w - inset, y), rib);
    }

    final cap = Paint()..color = frame;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.25, h * 0.08, w * 0.5, h * 0.12),
        const Radius.circular(1),
      ),
      cap,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.25, h * 0.80, w * 0.5, h * 0.12),
        const Radius.circular(1),
      ),
      cap,
    );
  }

  @override
  bool shouldRepaint(LanternPainter old) =>
      old.glow != glow || old.color != color || old.frame != frame;
}

/// A soft border around a pane that breathes while an AI waits in it.
class AttentionFrame extends StatefulWidget {
  const AttentionFrame({
    super.key,
    required this.attention,
    required this.child,
  });

  final ValueListenable<Attention> attention;
  final Widget child;

  @override
  State<AttentionFrame> createState() => _AttentionFrameState();
}

class _AttentionFrameState extends State<AttentionFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void initState() {
    super.initState();
    widget.attention.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(AttentionFrame old) {
    super.didUpdateWidget(old);
    if (old.attention != widget.attention) {
      old.attention.removeListener(_sync);
      widget.attention.addListener(_sync);
      _sync();
    }
  }

  void _sync() {
    final waiting = widget.attention.value.kind == AttentionKind.ask;
    if (waiting && !_breath.isAnimating) {
      _breath.repeat(reverse: true);
    } else if (!waiting && _breath.isAnimating) {
      _breath.stop();
    }
  }

  @override
  void dispose() {
    widget.attention.removeListener(_sync);
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: ValueListenableBuilder<Attention>(
              valueListenable: widget.attention,
              builder: (context, a, _) {
                if (a.kind != AttentionKind.ask) return const SizedBox.shrink();
                return AnimatedBuilder(
                  animation: _breath,
                  builder: (context, _) {
                    final t = Curves.easeInOut.transform(_breath.value);
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: pal.warning.withValues(alpha: 0.35 + 0.45 * t),
                          width: 2,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
