import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'record_notifier.dart';

class RecordButton extends StatefulWidget {
  const RecordButton({
    super.key,
    required this.status,
    required this.onTap,
    this.onPause,
  });

  final RecordStatus status;
  final VoidCallback? onTap;
  final VoidCallback? onPause;

  @override
  State<RecordButton> createState() => _RecordButtonState();
}

class _RecordButtonState extends State<RecordButton>
    with TickerProviderStateMixin {
  late final AnimationController _phase;
  late final AnimationController _morph;
  late final Listenable _repaint;
  bool _motionEnabled = false;

  bool get _isRecording => widget.status == RecordStatus.recording;
  bool get _isPaused => widget.status == RecordStatus.paused;
  bool get _isActive => _isRecording || _isPaused;

  @override
  void initState() {
    super.initState();
    _phase = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5600),
    );
    _morph = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 540),
      value: _isActive ? 1 : 0,
    );
    _repaint = Listenable.merge([_phase, _morph]);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motionEnabled =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    _updateMotion();
  }

  @override
  void didUpdateWidget(RecordButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status ||
        (oldWidget.onTap == null) != (widget.onTap == null)) {
      _updateMotion();
    }
  }

  void _updateMotion() {
    final target = _isActive ? 1.0 : 0.0;
    if (!_motionEnabled) {
      _morph.value = target;
    } else if (_morph.value != target || _morph.isAnimating) {
      _morph.animateTo(target, curve: Curves.easeInOutCubic);
    }

    final shouldRotate =
        _motionEnabled &&
        (_isRecording || (!_isActive && widget.onTap != null));
    if (shouldRotate) {
      if (!_phase.isAnimating) _phase.repeat();
    } else {
      _phase.stop();
    }
  }

  @override
  void dispose() {
    _phase.dispose();
    _morph.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final icon = !_isActive
        ? Icons.mic_rounded
        : !ios
        ? Icons.stop_rounded
        : _isPaused
        ? Icons.play_arrow_rounded
        : Icons.pause_rounded;
    final label = !_isActive
        ? 'Start recording'
        : !ios
        ? 'Finish recording'
        : _isPaused
        ? 'Resume recording'
        : 'Pause recording';

    return Column(
      children: [
        Semantics(
          button: true,
          enabled: widget.onTap != null,
          label: label,
          child: InkResponse(
            onTap: widget.onTap,
            radius: 120,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            child: RepaintBoundary(
              child: CustomPaint(
                key: const ValueKey('record-button-surface'),
                painter: _RecordSurface(
                  phase: _phase,
                  morph: _morph,
                  enabled:
                      widget.onTap != null ||
                      widget.status == RecordStatus.starting,
                  repaint: _repaint,
                ),
                child: SizedBox.square(
                  dimension: 240,
                  child: Center(
                    child: Icon(
                      icon,
                      size: 70,
                      color: AppColors.textPrimary.withValues(
                        alpha: widget.onTap != null || _isActive ? 1 : 0.48,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_isActive && widget.onPause != null) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: widget.onPause,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: AppColors.textPrimary,
            ),
            icon: Icon(
              _isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            ),
            label: Text(_isPaused ? 'Resume' : 'Pause'),
          ),
        ],
      ],
    );
  }
}

class _RecordSurface extends CustomPainter {
  _RecordSurface({
    required this.phase,
    required this.morph,
    required this.enabled,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final Animation<double> phase;
  final Animation<double> morph;
  final bool enabled;

  static const _lilac = Color(0xFFC3ABFF);
  static const _violet = Color(0xFF8A78F7);
  static const _glint = Color(0xFFFDFBFF);
  static const _electricBlue = Color(0xFF5364FF);
  static const _ultraviolet = Color(0xFFA15BFF);
  static const _rimPalette = [
    _electricBlue,
    _lilac,
    _glint,
    _ultraviolet,
    AppColors.accent,
    _electricBlue,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final baseRadius = size.shortestSide * 0.39;
    final bubble = morph.value;
    final angle = phase.value * 2 * math.pi;
    final rim = Rect.fromCircle(center: center, radius: baseRadius);
    final shape = _bubbleOutline(center, baseRadius, angle, bubble);

    if (bubble > 0) {
      canvas.drawPath(
        shape,
        Paint()
          ..color = AppColors.accent.withValues(alpha: 0.44 * bubble)
          ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 18),
      );
    }

    canvas.drawPath(
      shape,
      Paint()
        ..shader = RadialGradient(
          center: Alignment(
            -0.32 + 0.21 * bubble * math.cos(angle),
            -0.46 + 0.18 * bubble * math.sin(angle),
          ),
          radius: 0.94,
          colors: [
            Color.lerp(const Color(0xFF26213C), _lilac, bubble)!,
            Color.lerp(const Color(0xFF181629), _violet, bubble)!,
            Color.lerp(
              const Color(0xFF10101C),
              const Color(0xFF29235A),
              bubble,
            )!,
          ],
          stops: const [0, 0.46, 1],
        ).createShader(rim),
    );

    if (bubble > 0) {
      final light = Alignment(
        0.58 * math.cos(angle + 1.4),
        0.58 * math.sin(angle + 1.4),
      );
      canvas.drawPath(
        shape,
        Paint()
          ..shader = RadialGradient(
            center: light,
            radius: 0.78,
            colors: [
              const Color(0xFFCBD0FF).withValues(alpha: 0.70 * bubble),
              _electricBlue.withValues(alpha: 0.34 * bubble),
              _electricBlue.withValues(alpha: 0),
            ],
            stops: const [0, 0.55, 1],
          ).createShader(rim),
      );
      canvas.drawPath(
        shape,
        Paint()
          ..shader = RadialGradient(
            center: Alignment(-light.x, -light.y),
            radius: 0.69,
            colors: [
              _ultraviolet.withValues(alpha: 0.60 * bubble),
              _lilac.withValues(alpha: 0.24 * bubble),
              _lilac.withValues(alpha: 0),
            ],
            stops: const [0, 0.56, 1],
          ).createShader(rim),
      );
    }

    canvas.drawPath(
      shape,
      Paint()
        ..color = _violet.withValues(alpha: enabled ? 0.34 : 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    if (bubble < 1) {
      // Two sweeps fit into the slower bubble cycle.
      final rotation = 2 * angle;
      final tint = (1 + math.sin(2 * rotation + 0.35)) / 2;
      final sparkle = (1 + math.sin(3 * rotation + 0.8)) / 2;
      final intensity = (enabled ? 1.0 : 0.22) * (1 - bubble);
      final arcLength = 0.23 * (0.83 + 0.42 * tint);
      final colorDrift = 0.34 * math.sin(angle + math.pi / 3);
      const sampleCount = 32;
      final colors = <Color>[];
      final stops = <double>[];
      // Move the palette inside the arc's own fade, which keeps rotating.
      for (var sample = 0; sample <= sampleCount; sample++) {
        final position = sample / sampleCount;
        final shade = ((position - colorDrift) % 1) * (_rimPalette.length - 1);
        final index = math.min(shade.floor(), _rimPalette.length - 2);
        final color = Color.lerp(
          _rimPalette[index],
          _rimPalette[index + 1],
          shade - index,
        )!;
        final edgeDistance = math.min(position, 1 - position);
        final fade = Curves.easeInOut.transform(
          (edgeDistance / 0.31).clamp(0.0, 1.0),
        );
        colors.add(color.withValues(alpha: fade * intensity));
        stops.add(position * arcLength);
      }
      final sweep = SweepGradient(
        transform: GradientRotation(
          rotation - math.pi / 2 - arcLength * math.pi,
        ),
        colors: colors,
        stops: stops,
      ).createShader(rim);
      canvas.drawCircle(
        center,
        baseRadius,
        Paint()
          ..shader = sweep
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7 + 5 * sparkle
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawCircle(
        center,
        baseRadius,
        Paint()
          ..shader = sweep
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.1 + 2.1 * sparkle,
      );
    }

    if (bubble > 0) {
      final reflection = SweepGradient(
        transform: GradientRotation(angle + 0.85),
        colors: [
          _glint.withValues(alpha: 0),
          _electricBlue.withValues(alpha: 0.88 * bubble),
          _glint.withValues(alpha: 0.94 * bubble),
          _violet.withValues(alpha: 0.20 * bubble),
          _ultraviolet.withValues(alpha: 0.90 * bubble),
          _lilac.withValues(alpha: 0.72 * bubble),
          _glint.withValues(alpha: 0),
        ],
        stops: const [0, 0.11, 0.19, 0.40, 0.64, 0.79, 1],
      ).createShader(rim);
      canvas.drawPath(
        shape,
        Paint()
          ..shader = reflection
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawPath(
        shape,
        Paint()
          ..shader = reflection
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
  }

  Path _bubbleOutline(Offset center, double radius, double angle, double mix) {
    if (mix == 0) {
      return Path()..addOval(Rect.fromCircle(center: center, radius: radius));
    }

    const sampleCount = 40;
    final points = List.generate(sampleCount, (index) {
      final turn = 2 * math.pi * index / sampleCount;
      final ripple =
          0.039 * math.sin(2 * turn - angle) +
          0.016 * math.sin(2 * turn + 2 * angle) +
          0.028 * math.sin(3 * turn + 2 * angle) +
          0.010 * math.sin(angle);
      final distance = radius * (1 + mix * ripple);
      return center + Offset(math.cos(turn), math.sin(turn)) * distance;
    });
    final start = (points.last + points.first) / 2;
    final outline = Path()..moveTo(start.dx, start.dy);
    for (var index = 0; index < sampleCount; index++) {
      final point = points[index];
      final midpoint = (point + points[(index + 1) % sampleCount]) / 2;
      outline.quadraticBezierTo(point.dx, point.dy, midpoint.dx, midpoint.dy);
    }
    return outline..close();
  }

  @override
  bool shouldRepaint(_RecordSurface oldDelegate) =>
      enabled != oldDelegate.enabled ||
      phase != oldDelegate.phase ||
      morph != oldDelegate.morph;
}
