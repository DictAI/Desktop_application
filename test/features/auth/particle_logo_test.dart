import 'dart:math' as math;

import 'package:dict_ai/features/auth/presentation/particle_logo.dart';
import 'package:dict_ai/features/auth/presentation/particle_logo_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const logo = ParticleLogo();
  List<LogoStroke> at(double t) =>
      ParticleLogoMotion.frame(logo, t).toList(growable: false);
  final assembled = [
    for (final v in sobranoStrokeGeometry)
      (x: v[0], y: v[1], angle: v[2], length: v[3], width: v[4], opacity: v[5]),
  ];

  test('resting phase and loop exactly preserve all 914 source strokes', () {
    expect(assembled, hasLength(914));
    for (final phase in [0.0, .1, .2, 1.0]) {
      expect(at(phase), assembled);
    }
  });

  test(
    'Profile preserves assembled geometry and protects both static circles',
    () {
      const profile = ParticleLogo(withProfileCenter: true);
      for (final phase in [0.0, .1, .2, 1.0]) {
        expect(ParticleLogoMotion.frame(profile, phase), assembled);
      }
      for (var f = 0; f <= 240; f++) {
        final strokes = ParticleLogoMotion.frame(profile, f / 240).toList();
        expect(strokes.length, assembled.length);
        for (final p in strokes) {
          final extent = (p.length + p.width) / 2;
          final avatarDistance = math.sqrt(p.x * p.x + p.y * p.y);
          final dx = p.x - ProfileLogoCenter.editOffset;
          final dy = p.y - ProfileLogoCenter.editOffset;
          final editDistance = math.sqrt(dx * dx + dy * dy);
          if (avatarDistance - extent < ProfileLogoCenter.avatarRadius ||
              editDistance - extent < ProfileLogoCenter.editRadius) {
            fail('Profile stroke intersects the centre at frame $f: $p');
          }
        }
      }
    },
  );

  test('all frames preserve quadrants, source thickness and opacity', () {
    for (var f = 0; f <= 120; f++) {
      final strokes = at(f / 120);
      expect(strokes.length, assembled.length);
      for (var i = 0; i < strokes.length; i++) {
        final a = assembled[i], b = strokes[i];
        if (b.x.sign != a.x.sign ||
            b.y.sign != a.y.sign ||
            b.length != a.length ||
            b.width != a.width ||
            b.opacity != a.opacity ||
            !b.angle.isFinite ||
            b.x.abs() > .47 ||
            b.y.abs() > .47) {
          fail('Stroke $i left its half-plane, geometry or canvas at frame $f');
        }
      }
    }
  });

  test('expanded field opens diagonally and remains in motion at its turn', () {
    // Default cycle: 1.05s assembled followed by 3.35s continuous motion.
    const turn = (1050 + 3350 / 2) / 4400;
    final peak = at(turn);
    final before = at(turn - .012);
    final after = at(turn + .012);
    double diagonalReach(List<LogoStroke> s) =>
        s.map((p) => math.min(p.x.abs(), p.y.abs())).reduce(math.max);
    expect(diagonalReach(peak), greaterThan(diagonalReach(assembled) * 1.5));
    final extentX = peak.map((p) => p.x.abs()).reduce(math.max);
    final extentY = peak.map((p) => p.y.abs()).reduce(math.max);
    expect(extentX / extentY, inInclusiveRange(.85, 1.18));
    final moving = [
      for (var i = 0; i < peak.length; i++)
        if ((after[i].x - before[i].x).abs() +
                (after[i].y - before[i].y).abs() >
            .0001)
          i,
    ];
    expect(moving.length, greaterThan(peak.length * .8));
    expect(at(.99999).first.x, closeTo(assembled.first.x, .000001));
    expect(at(.99999).first.y, closeTo(assembled.first.y, .000001));
  });

  test('expanded field fills its center and all quadrants without a grid', () {
    const turn = (1050 + 3350 / 2) / 4400;
    final peak = at(turn);
    final radii = [for (final p in peak) math.max(p.x.abs(), p.y.abs())];
    final core = radii.where((r) => r < .11).length;
    final inner = radii.where((r) => r < .22).length;
    final outer = radii.where((r) => r > .33).length;
    expect(core / peak.length, inInclusiveRange(.035, .12));
    expect(inner / peak.length, inInclusiveRange(.17, .32));
    expect(outer / peak.length, inInclusiveRange(.30, .60));
    // Narrow strips on either axis must not form a cross-shaped void.
    final inside = peak.where((p) => math.max(p.x.abs(), p.y.abs()) < .30);
    expect(inside.where((p) => p.x.abs() < .025).length, greaterThan(15));
    expect(inside.where((p) => p.y.abs() < .025).length, greaterThan(15));

    // Measure coverage, not prescribed particle locations: each of the 36
    // coarse regions should contain some strokes, including all center cells.
    final cells = List<int>.filled(36, 0);
    for (final p in peak) {
      final col = ((p.x + .46) / .92 * 6).floor().clamp(0, 5);
      final row = ((p.y + .46) / .92 * 6).floor().clamp(0, 5);
      cells[row * 6 + col]++;
    }
    expect(cells.every((count) => count >= 5), isTrue);
    expect(cells.reduce(math.max), lessThan(peak.length * .065));

    double distance(LogoStroke p) => math.sqrt(p.x * p.x + p.y * p.y);
    var outward = 0;
    var inward = 0;
    for (var i = 0; i < peak.length; i++) {
      final delta = distance(peak[i]) - distance(assembled[i]);
      if (delta > .005) outward++;
      if (delta < -.005) inward++;
    }
    expect(outward, greaterThan(peak.length * .55));
    expect(inward, greaterThan(peak.length * .18));
  });
}
