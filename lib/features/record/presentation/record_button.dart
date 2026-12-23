import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'record_notifier.dart';

class RecordButton extends StatefulWidget {
  const RecordButton({
    super.key,
    required this.status,
    this.onTap,
    this.canPause = true,
  });

  final RecordStatus status;
  final VoidCallback? onTap;
  final bool canPause;

  @override
  State<RecordButton> createState() => _RecordButtonState();
}

enum _Glyph { mic, pause, stop }

typedef _LightFrame = ({double field, double gather, double rim});
typedef _GlyphFrame = ({double mic, double pause, double stop});

double _mix(double from, double to, double value) =>
    lerpDouble(from, to, value)!;

double _easeBetween(double start, double end, double value) =>
    Curves.easeInOut.transform(((value - start) / (end - start)).clamp(0, 1));

class _RecordButtonState extends State<RecordButton>
    with TickerProviderStateMixin {
  static const _start = Duration(milliseconds: 640);
  static const _gather = Duration(milliseconds: 560);
  static const _rest = Duration(milliseconds: 440);
  static const _afterFinish = Duration(milliseconds: 650);

  late final _phase = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5400),
  );
  late final _light = AnimationController(vsync: this, value: 1);
  late final _icons = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 220),
  );
  late final _pulse = AnimationController(
    vsync: this,
    value: 1,
    duration: _start,
  );
  late final _repaint = Listenable.merge([_phase, _light, _icons, _pulse]);

  late _LightFrame _lightFrom = _lightTo;
  late _LightFrame _lightTo = _target();
  late _GlyphFrame _glyphFrom = _glyphTo;
  late _GlyphFrame _glyphTo = _glyphTarget;
  bool _reduceMotion = false;
  bool _starting = false;
  bool _leavingContour = false;
  bool _returningToMic = false;

  bool get _live => widget.status == RecordStatus.recording;
  bool get _paused => widget.status == RecordStatus.paused;
  _Glyph get _glyph => _paused || (_live && !widget.canPause)
      ? _Glyph.stop
      : _live
      ? _Glyph.pause
      : _Glyph.mic;

  _LightFrame _target({double restingGather = 0}) => (
    field: _live || _paused ? 1 : 0,
    gather: _paused
        ? 1
        : _live
        ? 0
        : restingGather,
    rim: _paused ? 1 : 0,
  );

  _GlyphFrame get _glyphTarget => (
    mic: _glyph == _Glyph.mic ? 1 : 0,
    pause: _glyph == _Glyph.pause ? 1 : 0,
    stop: _glyph == _Glyph.stop ? 1 : 0,
  );

  _LightFrame _sampleLight() {
    final t = Curves.easeInOutCubic.transform(
      _leavingContour ? ((_light.value - .30) / .70).clamp(0, 1) : _light.value,
    );
    final fieldTime = _starting ? _easeBetween(.40, .96, _light.value) : t;
    return (
      field: _mix(_lightFrom.field, _lightTo.field, fieldTime),
      gather: _mix(_lightFrom.gather, _lightTo.gather, t),
      rim: _mix(_lightFrom.rim, _lightTo.rim, t),
    );
  }

  _GlyphFrame _sampleGlyph() {
    final t = _returningToMic
        ? _easeBetween(.46, 1, _icons.value)
        : Curves.easeInOut.transform(_icons.value);
    return (
      mic: _mix(_glyphFrom.mic, _glyphTo.mic, t),
      pause: _mix(_glyphFrom.pause, _glyphTo.pause, t),
      stop: _mix(_glyphFrom.stop, _glyphTo.stop, t),
    );
  }

  @override
  void initState() {
    super.initState();
    _lightFrom = _lightTo = _target();
    _glyphFrom = _glyphTo = _glyphTarget;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _light.value = _icons.value = _pulse.value = 1;
    }
    _syncPhase();
  }

  @override
  void didUpdateWidget(RecordButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previouslyActive =
        oldWidget.status == RecordStatus.recording ||
        oldWidget.status == RecordStatus.paused;
    final start = _live && !previouslyActive;
    final light = _sampleLight();
    final target = _target(restingGather: light.gather);
    if (target != _lightTo) {
      _lightFrom = start && light.field == 0
          ? (field: light.field, gather: 0, rim: light.rim)
          : light;
      _leavingContour = target.field == 0 && light.rim > 0;
      _lightTo = target;
      _starting = start;
      _light.duration = start
          ? _start
          : _live || _paused
          ? _gather
          : _leavingContour
          ? _afterFinish
          : _rest;
      _run(_light);
    }

    final glyph = _glyphTarget;
    if (glyph != _glyphTo) {
      _glyphFrom = _sampleGlyph();
      _glyphTo = glyph;
      // Let the completion dialog clear enough to see the graphite return.
      _returningToMic = glyph.mic == 1 && _leavingContour;
      _icons.duration = _returningToMic
          ? const Duration(milliseconds: 410)
          : const Duration(milliseconds: 220);
      _run(_icons);
    }
    if (start) _run(_pulse);
    _syncPhase();
  }

  void _run(AnimationController controller) {
    if (_reduceMotion) {
      controller.value = 1;
    } else {
      controller.forward(from: 0);
    }
  }

  void _syncPhase() {
    if (!_reduceMotion && _live) {
      if (!_phase.isAnimating) _phase.repeat();
    } else {
      // Freeze the visible positions while their paths bend toward the rim.
      _phase.stop();
    }
  }

  @override
  void dispose() {
    _phase.dispose();
    _light.dispose();
    _icons.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = switch (_glyph) {
      _Glyph.mic => 'Start recording',
      _Glyph.pause => 'Pause recording',
      _Glyph.stop => 'Stop recording',
    };

    return Center(
      child: Semantics(
        button: true,
        enabled: widget.onTap != null,
        label: label,
        child: InkResponse(
          onTap: widget.onTap,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          child: SizedBox.square(
            dimension: 210,
            child: OverflowBox(
              minWidth: 282,
              maxWidth: 282,
              minHeight: 282,
              maxHeight: 282,
              child: RepaintBoundary(
                child: CustomPaint(
                  key: const ValueKey('record-button-surface'),
                  painter: _RecordSurface(
                    light: _sampleLight,
                    glyph: _sampleGlyph,
                    phase: _phase,
                    pulse: _pulse,
                    repaint: _repaint,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

typedef _Spot = ({
  Offset position,
  double width,
  double length,
  double tilt,
  Color color,
  double opacity,
});

class _RecordSurface extends CustomPainter {
  _RecordSurface({
    required this.light,
    required this.glyph,
    required this.phase,
    required this.pulse,
    required Listenable repaint,
  }) : super(repaint: repaint);

  static const _radius = 96.0;
  static const _graphite = Color(0xff2e2e30);
  static const _deepMint = Color(0xff133d35);
  static const _midMint = Color(0xff42a78e);
  static const _pearl = Color(0xfff0fffa);
  static const _disc = Rect.fromLTWH(
    -_radius,
    -_radius,
    _radius * 2,
    _radius * 2,
  );
  static const _unit = Rect.fromLTWH(-1, -1, 2, 2);
  static final _discPath = Path()..addOval(_disc);

  final _LightFrame Function() light;
  final _GlyphFrame Function() glyph;
  final Animation<double> phase, pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final visual = light();
    final icons = glyph();
    final t = phase.value * 2 * math.pi;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    _scene(canvas, t, visual, icons);
    if (pulse.value > 0 && pulse.value < 1) {
      _halo(canvas, t, visual, icons);
    }
    canvas.restore();
  }

  void _scene(Canvas canvas, double t, _LightFrame visual, _GlyphFrame icons) {
    final liquid = visual.field * (1 - visual.gather);
    final base = Color.lerp(_graphite, const Color(0xff0a2420), liquid)!;
    canvas.drawCircle(Offset.zero, _radius, Paint()..color = base);

    if (visual.field > 0 && visual.gather < 1) {
      canvas.save();
      canvas.clipPath(_discPath);
      for (final spot in _spots(t)) {
        _drawSpot(canvas, spot, visual);
      }
      final shade = liquid * .50;
      final center = Rect.fromCircle(center: Offset.zero, radius: 34);
      canvas.drawRect(
        center,
        Paint()
          ..shader = RadialGradient(
            colors: [
              _deepMint.withValues(alpha: shade),
              _deepMint.withValues(alpha: 0),
            ],
          ).createShader(center),
      );
      canvas.restore();
    }

    final rim = _easeBetween(.73, 1, visual.rim);
    if (rim > 0) {
      canvas.drawCircle(
        Offset.zero,
        _radius - 1,
        Paint()
          ..color = AppColors.accent.withValues(alpha: rim)
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }

    _drawGlyph(canvas, _micPath, icons.mic, scale: 50);
    _drawGlyph(canvas, _pausePath, icons.pause);
    _drawGlyph(canvas, _stopPath, icons.stop);
  }

  List<_Spot> _spots(double t) => [
    (
      position: Offset(.51 * math.cos(t + .2), .44 * math.sin(t + .2)),
      width: .56,
      length: .84,
      tilt: -.78 + .32 * math.sin(t),
      color: AppColors.accent,
      opacity: .73,
    ),
    (
      position: Offset(-.46 * math.cos(2 * t - .8), .45 * math.sin(t + 2.4)),
      width: .45,
      length: .76,
      tilt: .83 + .48 * math.cos(t),
      color: _midMint,
      opacity: .89,
    ),
    (
      position: Offset(.35 * math.sin(t - .6), -.48 * math.cos(t - .6)),
      width: .30 + .045 * math.sin(2 * t),
      length: .64,
      tilt: -.95 + .36 * math.sin(t),
      color: _pearl,
      opacity: .74,
    ),
    (
      position: Offset.fromDirection(t + 2.9, .88),
      width: .24,
      length: .50,
      tilt: .18,
      color: AppColors.accentHover,
      opacity: .55,
    ),
    (
      position: Offset.fromDirection(-t + .95 + .15 * math.sin(t), .92),
      width: .21,
      length: .39,
      tilt: -.22,
      color: AppColors.accent,
      opacity: .50,
    ),
    (
      position: Offset(-.61 * math.sin(t + .4), .50 * math.cos(t + .4)),
      width: .48,
      length: .72,
      tilt: .43 + .37 * math.cos(t),
      color: _deepMint,
      opacity: .44,
    ),
  ];

  void _drawSpot(Canvas canvas, _Spot spot, _LightFrame visual) {
    final distance = spot.position.distance;
    final angle = spot.position.direction;
    final delay = (1 - distance) * .35;
    final gathered = _easeBetween(delay, .84 + delay * .35, visual.gather);
    final arcMix = _easeBetween(.43, .96, gathered);
    final settled = _easeBetween(.82, 1, visual.rim);
    final opacity = spot.opacity * visual.field * (1 - settled);
    final center = Offset.fromDirection(
      angle,
      _radius * _mix(distance, .986, gathered),
    );
    final rotation = angle + spot.tilt * (1 - gathered);

    if (arcMix < 1 && opacity > 0) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(rotation);
      canvas.scale(
        _radius * _mix(spot.width, .024, gathered),
        _radius * _mix(spot.length, .63, gathered),
      );
      final strength = opacity * (1 - arcMix);
      canvas.drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = RadialGradient(
            colors: [
              spot.color.withValues(alpha: strength),
              spot.color.withValues(alpha: strength * .64),
              spot.color.withValues(alpha: strength * .23),
              spot.color.withValues(alpha: 0),
            ],
            stops: const [0, .35, .68, 1],
          ).createShader(_unit),
      );
      canvas.restore();
    }

    final nearEdge = _easeBetween(.67, .96, center.distance / _radius);
    final glint = opacity * nearEdge * (.28 + .72 * arcMix);
    if (glint > 0) {
      _edgeLight(canvas, angle, _mix(.47, .98, gathered), glint, spot.color);
    }
  }

  void _edgeLight(
    Canvas canvas,
    double angle,
    double span,
    double strength,
    Color color,
  ) {
    // Stretch each moving light into its own arc before the continuous rim forms.
    canvas.save();
    canvas.rotate(angle - span / 2);
    canvas.drawArc(
      _disc.deflate(1.7),
      0,
      span,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2)
        ..shader = SweepGradient(
          endAngle: span,
          colors: [
            color.withValues(alpha: 0),
            color.withValues(alpha: strength),
            color.withValues(alpha: 0),
          ],
          stops: const [0, .5, 1],
        ).createShader(_disc),
    );
    canvas.restore();
  }

  void _halo(Canvas canvas, double t, _LightFrame visual, _GlyphFrame icons) {
    final elapsed = pulse.value;
    final travel = Curves.easeInOutSine.transform(elapsed);
    final crest = _mix(4, 125, travel);
    final width = math.min(16.0, crest * .64);
    final strength =
        _easeBetween(0, .17, elapsed) * (1 - _easeBetween(.68, 1, elapsed));
    if (strength == 0) return;

    final outer = crest + width;
    final bounds = Rect.fromCircle(center: Offset.zero, radius: outer);
    final stops = [
      0.0,
      (crest - width) / outer,
      (crest - width * .50) / outer,
      crest / outer,
      (crest + width * .50) / outer,
      1.0,
    ];
    Shader annulus(List<Color> colors) => RadialGradient(
      radius: .5,
      colors: colors,
      stops: stops,
    ).createShader(bounds);

    // Composite a blurred copy of the scene using the same annular mask as
    // the light. The transparent center and the exterior retain sharp detail.
    if (crest - width < _radius) {
      canvas.saveLayer(bounds, Paint());
      canvas.saveLayer(
        bounds.inflate(12),
        Paint()..imageFilter = ImageFilter.blur(sigmaX: 4.0, sigmaY: 4.0),
      );
      canvas.drawRect(bounds.inflate(12), Paint()..color = Colors.black);
      _scene(canvas, t, visual, icons);
      canvas.restore();
      canvas.drawRect(
        bounds,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = annulus([
            Colors.transparent,
            Colors.transparent,
            Colors.white.withValues(alpha: strength * .72),
            Colors.white.withValues(alpha: strength),
            Colors.white.withValues(alpha: strength * .72),
            Colors.transparent,
          ]),
      );
      canvas.restore();
    }

    canvas.drawCircle(
      Offset.zero,
      outer,
      Paint()
        ..shader = annulus([
          Colors.transparent,
          _deepMint.withValues(alpha: 0),
          AppColors.accentHover.withValues(alpha: strength * .38),
          _pearl.withValues(alpha: strength * .82),
          _midMint.withValues(alpha: strength * .35),
          _deepMint.withValues(alpha: 0),
        ]),
    );
  }

  static final _micPath = _makeMic();
  static final _pausePath = Path()
    ..addRRect(
      RRect.fromLTRBR(-.41, -.56, -.12, .56, const Radius.circular(.075)),
    )
    ..addRRect(
      RRect.fromLTRBR(.12, -.56, .41, .56, const Radius.circular(.075)),
    );
  static final _stopPath = Path()
    ..addRRect(
      RRect.fromLTRBR(-.48, -.48, .48, .48, const Radius.circular(.085)),
    );

  static Path _makeMic() {
    final cradle = Path()
      ..moveTo(-.45, -.08)
      ..cubicTo(-.45, .49, .45, .49, .45, -.08)
      ..lineTo(.45, -.15)
      ..quadraticBezierTo(.45, -.28, .32, -.21)
      ..lineTo(.32, -.08)
      ..cubicTo(.32, .32, -.32, .32, -.32, -.08)
      ..lineTo(-.32, -.21)
      ..quadraticBezierTo(-.45, -.28, -.45, -.15)
      ..close();
    final capsule = Path()
      ..addRRect(
        RRect.fromLTRBR(-.26, -.66, .26, .16, const Radius.circular(.26)),
      );
    final stem = Path()
      ..addRRect(
        RRect.fromLTRBR(-.07, .27, .07, .56, const Radius.circular(.07)),
      );
    final base = Path()
      ..addRRect(
        RRect.fromLTRBR(-.25, .48, .25, .61, const Radius.circular(.065)),
      );
    return Path.combine(
      PathOperation.union,
      Path.combine(PathOperation.union, cradle, capsule),
      Path.combine(PathOperation.union, stem, base),
    );
  }

  void _drawGlyph(
    Canvas canvas,
    Path path,
    double amount, {
    double scale = 34.56,
  }) {
    if (amount <= 0) return;
    final paint = Paint()
      ..color = Colors.white.withValues(
        alpha: math.pow(amount, .83).toDouble(),
      );
    canvas.save();
    canvas.scale(scale);
    if (amount < 1) {
      paint.maskFilter = MaskFilter.blur(BlurStyle.normal, (1 - amount) * .16);
    }
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RecordSurface old) =>
      old.light != light ||
      old.glyph != glyph ||
      old.phase != phase ||
      old.pulse != pulse;
}
