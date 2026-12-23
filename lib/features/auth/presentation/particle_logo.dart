import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'particle_logo_data.dart';

/// Normalized centre, angle (radians), centreline length and stroke width.
typedef LogoStroke = ({
  double x,
  double y,
  double angle,
  double length,
  double width,
  double opacity,
});

/// The normalized geometry of the stationary Profile avatar and pencil.
/// Both fit within the opening in the assembled source strokes.
abstract final class ProfileLogoCenter {
  static const avatarRadius = .164;
  static const editRadius = .052;
  static const editOffset = .14 / math.sqrt2;
}

class ParticleLogo extends StatefulWidget {
  const ParticleLogo({
    super.key,
    this.color = const Color(0xFFA7F2E4),
    this.size = 176,
    this.cycleDuration = const Duration(milliseconds: 4400),
    this.fieldDuration = const Duration(milliseconds: 1050),
    this.assemblyDuration = const Duration(milliseconds: 1150),
    this.pauseDuration = const Duration(milliseconds: 1050),
    this.returnDuration = const Duration(milliseconds: 1150),
    this.waveAmplitude = .027,
    this.intensity = 1,
    this.active = true,
    this.withProfileCenter = false,
  });
  final Color color;
  final double size, waveAmplitude, intensity;
  final Duration cycleDuration,
      fieldDuration,
      assemblyDuration,
      pauseDuration,
      returnDuration;
  final bool active, withProfileCenter;
  @override
  State<ParticleLogo> createState() => _ParticleLogoState();
}

class _ParticleLogoState extends State<ParticleLogo>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: widget.cycleDuration,
  );
  AppLifecycleState? _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = WidgetsBinding.instance.lifecycleState;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ParticleLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cycleDuration != oldWidget.cycleDuration) {
      _clock.duration = widget.cycleDuration;
      _clock.stop();
    }
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    _sync();
  }

  void _sync() {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final running =
        widget.active &&
        !reduce &&
        (_lifecycle == null || _lifecycle == AppLifecycleState.resumed) &&
        TickerMode.of(context) &&
        sobranoStrokeGeometry.isNotEmpty;
    if (running && !_clock.isAnimating) {
      _clock.repeat();
    } else if (!running) {
      _clock.stop();
    }
    if (reduce) {
      _clock.value = 0; // The resting phase is the exact assembled logo.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Sobrano logo',
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _ParticlePainter(_clock, widget),
      ),
    ),
  );
}

class _Particle {
  const _Particle(
    this.target,
    this.expanded,
    this.timing,
    this.rotation,
    this.phase,
    this.bend,
  );
  final LogoStroke target;
  final Offset expanded;
  final double timing, rotation, phase, bend;
}

/// A continuously deforming copy of the source geometry. Every stroke has its
/// own origin in the assembled logo; there is no destination grid or assignment
/// between unrelated regions of the composition.
@visibleForTesting
class ParticleLogoMotion {
  static final List<_Particle> _particles = _createParticles();

  static List<_Particle> _createParticles() {
    final random = math.Random(8352);
    // Independent seed: the approved timing, rotations and wave phases stay
    // unchanged when adjusting only the expanded distribution.
    final distribution = math.Random(4129);
    return sobranoStrokeGeometry
        .map((v) {
          final target = (
            x: v[0],
            y: v[1],
            angle: v[2],
            length: v[3],
            width: v[4],
            opacity: v[5],
          );
          final x = target.x.abs(), y = target.y.abs();
          final extent = math.max(x, y);
          final diamond = x + y;

          // L1 (diamond) to L-infinity (square) radial deformation. The small
          // variation in radial reach breaks the rigid outlines, while a positive
          // component-wise mapping preserves both half-planes, including the axes.
          const limit = .44;
          final minimum = extent * 1.02;
          final squareReach =
              (diamond * 1.04 - minimum) / math.max(.001, limit - minimum);
          final reach =
              squareReach.clamp(0.0, 1.0) * (.68 + .23 * random.nextDouble()) +
              .07 * random.nextDouble();
          final expandedExtent = minimum + (limit - minimum) * reach;
          // Open the diagonal sectors slightly rather than concentrating a whole
          // band of original strokes on the axes. This is a smooth angular warp,
          // not a remapping to unrelated points.
          final exponent = .74 + .15 * random.nextDouble();
          final radial = extent == 0
              ? Offset.zero
              : Offset(
                  target.x.sign *
                      expandedExtent *
                      math.pow(x / extent, exponent).toDouble(),
                  target.y.sign *
                      expandedExtent *
                      math.pow(y / extent, exponent).toDouble(),
                );
          final route = distribution.nextDouble();
          final radiusSample = distribution.nextDouble();
          final angleSample = distribution.nextDouble();
          final expanded = _fillInterior(
            radial,
            route,
            radiusSample,
            angleSample,
          );
          // A few strokes take a shallow tangential arc while sharing the same
          // expansion pulse. Positive component scales keep them in their
          // original quadrant, including near the axes.
          final bend = distribution.nextDouble() < .36
              ? (distribution.nextDouble() - .5) * .32
              : 0.0;
          return _Particle(
            target,
            expanded,
            (random.nextDouble() - .5) * .16,
            (random.nextDouble() - .5) * 1.55,
            random.nextDouble() * math.pi * 2,
            bend,
          );
        })
        .toList(growable: false);
  }

  static Offset _fillInterior(
    Offset radial,
    double route,
    double radiusSample,
    double angleSample,
  ) {
    final x = radial.dx.abs(), y = radial.dy.abs();
    final extent = math.max(x, y);
    if (extent == 0) return Offset.zero;

    // Describe the direction continuously along a quadrant of the square's
    // perimeter: 0 = horizontal axis, .5 = diagonal, 1 = vertical axis.
    // This does not assign individual strokes to cells or reorder quadrants.
    var direction = x >= y ? .5 * y / x : 1 - .5 * x / y;
    final double reach;
    if (route < .46) {
      // Sample by area, not radius, so the interior is filled without piling
      // strokes up in the very center. Perturb the original direction without
      // excluding the axes: blending two angles would leave cross-shaped gaps.
      reach = .315 * math.sqrt(radiusSample);
      direction +=
          .10 * math.sin(2 * math.pi * direction) + .64 * (angleSample - .5);
    } else {
      // Most strokes continue outward. Smoothly distribute their existing
      // radial reach across the middle/outer band, opening diagonal sectors.
      reach = ui.lerpDouble(
        .30,
        .44,
        ((extent - .21) / (.44 - .21)).clamp(0.0, 1.0),
      )!;
      direction +=
          .12 * math.sin(2 * math.pi * direction) + .13 * (angleSample - .5);
    }
    // Reflect at the axes rather than crossing them or clumping at a limit.
    if (direction < 0) direction = -direction;
    if (direction > 1) direction = 2 - direction;

    return Offset(
      radial.dx.sign * reach * math.min(1.0, 2 * (1 - direction)),
      radial.dy.sign * reach * math.min(1.0, 2 * direction),
    );
  }

  /// The same frames used by the painter and by trajectory regression tests.
  static Iterable<LogoStroke> frame(ParticleLogo settings, double phase) sync* {
    // Keep the existing full cycle. The former field hold is now part of
    // continuous motion; the only dwell is on the assembled logo.
    final hold = math.max(0, settings.pauseDuration.inMilliseconds);
    final travel = math.max(
      1,
      settings.fieldDuration.inMilliseconds +
          settings.returnDuration.inMilliseconds +
          settings.assemblyDuration.inMilliseconds,
    );
    final t = ((phase.clamp(0.0, 1.0) * (hold + travel) - hold) / travel).clamp(
      0.0,
      1.0,
    );
    if (t == 0 || t == 1) {
      for (final p in _particles) {
        yield p.target;
      }
      return;
    }
    final sine = math.sin(math.pi * t);
    final envelope = sine * sine;
    final oscillation = t * math.pi * 2;
    final drift = (settings.waveAmplitude * settings.intensity).clamp(0.0, .06);

    for (final p in _particles) {
      // Neighbours share the pulse, but individual turning points are
      // staggered. At the outermost turn the structure keeps moving.
      final local = t + p.timing * sine;
      final radial = math.sin(math.pi * local);
      final spread = radial * radial;
      final target = p.target;
      final spatialPhase = target.x * 9 + target.y * 7;
      final ripple = oscillation + spatialPhase + p.phase * .25;
      final driftX = 1 + drift * envelope * math.sin(ripple);
      final driftY = 1 + drift * envelope * math.cos(ripple + .55);
      final arc = p.bend * 4 * spread * (1 - spread);
      var x =
          ui.lerpDouble(target.x, p.expanded.dx, spread)! * driftX * (1 + arc);
      var y =
          ui.lerpDouble(target.y, p.expanded.dy, spread)! * driftY * (1 - arc);
      final angle =
          target.angle +
          p.rotation * spread +
          .12 * envelope * math.sin(oscillation + p.phase);
      if (settings.withProfileCenter) {
        final position = _avoidProfileCenter(Offset(x, y), target, spread);
        x = position.dx;
        y = position.dy;
      }
      yield (
        x: x,
        y: y,
        angle: angle,
        length: target.length,
        width: target.width,
        opacity: target.opacity,
      );
    }
  }

  static Offset _avoidProfileCenter(
    Offset position,
    LogoStroke stroke,
    double spread,
  ) {
    final radius = position.distance;
    final direction = radius > 0
        ? position / radius
        : Offset(stroke.x, stroke.y) / Offset(stroke.x, stroke.y).distance;
    // The full rotating stroke (including round caps) must clear both circles.
    final extent = (stroke.length + stroke.width) / 2 + .002;
    const editCenter = Offset(
      ProfileLogoCenter.editOffset,
      ProfileLogoCenter.editOffset,
    );
    final editClearance = ProfileLogoCenter.editRadius + extent;
    final projection =
        direction.dx * editCenter.dx + direction.dy * editCenter.dy;
    final discriminant =
        editClearance * editClearance -
        (editCenter.distanceSquared - projection * projection);
    var clearance = ProfileLogoCenter.avatarRadius + extent;
    if (projection > 0 && discriminant > 0) {
      clearance = math.max(clearance, projection + math.sqrt(discriminant));
    }
    // Gradually distribute inward-moving particles over the available annulus.
    // Their angular trajectory, per-particle timing and rotation stay intact.
    const outer = .40;
    final remapped = clearance + radius * (outer - clearance) / outer;
    final adjusted = radius < outer
        ? math.max(clearance, ui.lerpDouble(radius, remapped, spread)!)
        : radius;
    return direction * adjusted;
  }
}

class _ParticlePainter extends CustomPainter {
  _ParticlePainter(this.phase, this.settings) : super(repaint: phase);
  final Animation<double> phase;
  final ParticleLogo settings;
  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide;
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(unit);
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final stroke in ParticleLogoMotion.frame(settings, phase.value)) {
      paint.color = settings.color.withValues(
        alpha: settings.color.a * stroke.opacity,
      );
      paint.strokeWidth = stroke.width;
      final pos = Offset(stroke.x, stroke.y);
      final vector =
          Offset(math.cos(stroke.angle), math.sin(stroke.angle)) *
          (stroke.length / 2);
      canvas.drawLine(pos - vector, pos + vector, paint);
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.settings != settings;
}
