import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'sobrano.dart';

/// The four shoulders frame a shared opening. Never ship a raster crop.
class SobranoMark extends StatefulWidget {
  const SobranoMark({
    super.key,
    this.size = 36,
    this.loading = false,
    this.color = InkTone.mint,
  });
  final double size;
  final bool loading;
  final Color color;
  @override
  State<SobranoMark> createState() => _MarkState();
}

class _MarkState extends State<SobranoMark>
    with SingleTickerProviderStateMixin {
  late final _phase = AnimationController(vsync: this, duration: Pulse.cycle);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(SobranoMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final moving =
        widget.loading &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (moving && !_phase.isAnimating) _phase.repeat();
    if (!moving) _phase.reset();
  }

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.loading ? 'Loading' : null,
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _Mark(
          widget.color,
          _phase,
          widget.loading && !MediaQuery.disableAnimationsOf(context),
        ),
      ),
    ),
  );
}

class _Mark extends CustomPainter {
  _Mark(this.color, this.phase, this.moving) : super(repaint: phase);
  final Color color;
  final Animation<double> phase;
  final bool moving;

  static final _shoulders = Path()
    ..moveTo(-22, -17)
    ..cubicTo(-27, -23, -22, -33, -12, -36)
    ..cubicTo(-9, -24, 9, -24, 12, -36)
    ..cubicTo(22, -33, 27, -23, 22, -17)
    ..lineTo(17, -14)
    ..lineTo(14, -22)
    ..lineTo(13, -18)
    ..quadraticBezierTo(0, -24, -13, -18)
    ..lineTo(-14, -22)
    ..lineTo(-17, -14)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.shortestSide / 100);
    for (int i = 0; i < 4; i++) {
      canvas.save();
      if (moving) {
        final pulse = (1 - math.cos(2 * math.pi * (phase.value - i / 4))) / 2;
        canvas.translate(0, 7 * pulse * pulse);
      }
      canvas.drawCircle(const Offset(0, -40), 9, paint);
      canvas.drawPath(_shoulders, paint);
      canvas.restore();
      canvas.rotate(math.pi / 2);
    }
  }

  @override
  bool shouldRepaint(_Mark old) =>
      color != old.color || moving != old.moving || phase != old.phase;
}

/// The parent controls the visual state. No microphone or session access.
class FocusMicrophone extends StatefulWidget {
  const FocusMicrophone({
    super.key,
    required this.active,
    required this.onPressed,
    this.animate = true,
    this.size = 280,
  });
  final bool active, animate;
  final VoidCallback onPressed;
  final double size;
  @override
  State<FocusMicrophone> createState() => _MicrophoneState();
}

class _MicrophoneState extends State<FocusMicrophone>
    with SingleTickerProviderStateMixin {
  late final _phase = AnimationController(vsync: this, duration: Pulse.orbit);

  void _sync() {
    if (widget.animate &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled) {
      if (!_phase.isAnimating) _phase.repeat();
    } else {
      _phase.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(FocusMicrophone old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    toggled: widget.active,
    label: 'Preview microphone animation',
    child: GestureDetector(
      onTap: widget.onPressed,
      behavior: HitTestBehavior.opaque,
      child: SizedBox.square(
        dimension: widget.size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: widget.active ? 1 : 0),
                  duration: Pulse.time(context, Pulse.sheet),
                  curve: Pulse.curve,
                  builder: (_, value, _) =>
                      CustomPaint(painter: _Orbit(_phase, value)),
                ),
              ),
            ),
            if (widget.active)
              const Icon(Icons.pause_rounded, size: 54, color: InkTone.text)
            else
              const CustomPaint(size: Size.square(45), painter: _MicGlyph()),
          ],
        ),
      ),
    ),
  );
}

class _MicGlyph extends CustomPainter {
  const _MicGlyph();
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 32);
    final ink = Paint()
      ..color = InkTone.text
      ..strokeWidth = 2.1
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(10.65, 2.1, 10.7, 18.4),
        const Radius.circular(5.35),
      ),
      ink,
    );
    c.drawPath(
      Path()
        ..moveTo(6, 15.4)
        ..cubicTo(6, 28.6, 26, 28.6, 26, 15.4)
        ..moveTo(16, 25.4)
        ..lineTo(16, 30)
        ..moveTo(12, 30)
        ..lineTo(20, 30),
      ink,
    );
  }

  @override
  bool shouldRepaint(_MicGlyph old) => false;
}

class _Orbit extends CustomPainter {
  _Orbit(this.phase, this.active) : super(repaint: phase);
  final Animation<double> phase;
  final double active;
  // Build the contour mesh once. Only its transforms change during the cycle.
  static final _mesh = List.generate(72, (k) {
    final t = k / 71;
    final path = Path();
    for (int j = 0; j < 192; j++) {
      final q = j * math.pi / 96;
      final r =
          95 +
          19 * math.cos(t * math.pi * 1.6 + q * 2 + .1) +
          8 * math.sin(q * 3 - .86 - t * 3) +
          9 * math.cos(q * 2 - 2 * t) +
          2 * math.cos(5 * q + 3 * t);
      final x = r * math.cos(q), y = r * math.sin(q);
      if (j == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path..close();
  });
  static final _shaders = List.generate(
    2,
    (index) => List.generate(_mesh.length, (k) {
      final t = k / (_mesh.length - 1);
      final peak = .18 + .72 * math.pow(math.cos(t * math.pi + .2), 4);
      const colors = [
        InkTone.green,
        InkTone.mint,
        InkTone.ice,
        InkTone.green,
        InkTone.mint,
        InkTone.text,
        InkTone.green,
        InkTone.green,
      ];
      const alpha = [.29, .94, .52, .24, .98, .71, .22, .29];
      return SweepGradient(
        colors: [
          for (final (i, col) in colors.indexed)
            Color.lerp(col, InkTone.mint, index == 1 ? .44 : 0)!.withValues(
              alpha: (alpha[i] * peak * (index == 1 ? 1.38 : 1)).clamp(0, 1),
            ),
        ],
        transform: GradientRotation(.48 + t * .73),
      ).createShader(const Rect.fromLTWH(-130, -130, 260, 260));
    }),
  );
  @override
  void paint(Canvas c, Size s) {
    final angle = phase.value * math.pi * 2;
    c.translate(s.width / 2, s.height / 2);
    c.scale(
      s.shortestSide /
          280 *
          (.98 +
              .016 * math.sin(angle * 2 + 1) +
              .022 * active * math.sin(angle * 5)),
    );
    c.rotate(angle);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .91;
    for (final (i, path) in _mesh.indexed) {
      c.save();
      c.rotate((.095 + .12 * active) * math.sin(angle * 2 + i * .064));
      for (final (j, opacity) in [1 - active, active].indexed) {
        if (opacity == 0) continue;
        pen
          ..color = Colors.white.withValues(alpha: opacity)
          ..shader = _shaders[j][i];
        c.drawPath(path, pen);
      }
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_Orbit old) => phase != old.phase || active != old.active;
}
