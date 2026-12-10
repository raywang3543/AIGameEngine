import 'dart:math' as math;

import 'package:vector_math/vector_math.dart';

import 'particles.dart';

enum _Shape { peony, chrysanthemum, ring, willow, crossette, palm }

typedef _Style = ({
  int rays,
  double speed,
  double drag,
  double gravity,
  double life,
  double trail,
  double width,
});

const _styles = <_Shape, _Style>{
  _Shape.peony: (
    rays: 104,
    speed: 4.4,
    drag: 1.54,
    gravity: 0.72,
    life: 1.38,
    trail: 0.17,
    width: 0.029,
  ),
  _Shape.chrysanthemum: (
    rays: 112,
    speed: 4.0,
    drag: 1.33,
    gravity: 0.65,
    life: 1.76,
    trail: 0.43,
    width: 0.024,
  ),
  _Shape.ring: (
    rays: 58,
    speed: 3.1,
    drag: 1.28,
    gravity: 0.55,
    life: 1.48,
    trail: 0.24,
    width: 0.024,
  ),
  _Shape.willow: (
    rays: 83,
    speed: 2.74,
    drag: 0.86,
    gravity: 0.98,
    life: 3.38,
    trail: 0.91,
    width: 0.022,
  ),
  _Shape.crossette: (
    rays: 19,
    speed: 3.52,
    drag: 1.42,
    gravity: 0.63,
    life: 1.55,
    trail: 0.28,
    width: 0.029,
  ),
  _Shape.palm: (
    rays: 13,
    speed: 3.29,
    drag: 0.96,
    gravity: 0.95,
    life: 2.54,
    trail: 0.77,
    width: 0.048,
  ),
};

final _rose = Vector3(1.0, 0.14, 0.37);
final _ice = Vector3(0.10, 0.54, 1.0);
final _gold = Vector3(1.0, 0.60, 0.15);
final _lilac = Vector3(0.59, 0.18, 1.0);
final _mint = Vector3(0.16, 1.0, 0.68);
final _apricot = Vector3(1.0, 0.36, 0.12);
final _white = Vector3(1.0, 0.89, 0.73);

/// A repeating show, evaluated directly from display time. Smoke from the
/// final volley carries across the boundary into the next opening volley.
class Fireworks {
  Fireworks() {
    final cues = [
      (0.12, -4.55, 2.80, _Shape.peony, _rose, 1.08),
      (0.54, 4.50, 2.68, _Shape.chrysanthemum, _ice, 1.03),
      (1.22, 4.96, 4.20, _Shape.ring, _gold, 0.67),
      (1.84, -4.65, 3.84, _Shape.willow, _gold, 0.83),
      (2.58, 4.24, 2.55, _Shape.crossette, _mint, 0.95),
      (3.32, -2.48, 4.31, _Shape.palm, _apricot, 0.81),
      (4.32, -4.80, 2.56, _Shape.ring, _lilac, 0.97),
      (4.93, 4.88, 3.66, _Shape.willow, _gold, 0.88),
      (5.79, -4.88, 3.55, _Shape.chrysanthemum, _mint, 0.91),
      (6.59, 4.31, 3.56, _Shape.peony, _rose, 0.96),
      (7.27, -4.46, 2.48, _Shape.crossette, _lilac, 0.99),
      (8.03, 3.78, 2.74, _Shape.palm, _apricot, 0.94),
      (8.92, -4.46, 3.40, _Shape.peony, _ice, 1.02),
      (9.83, 4.56, 3.56, _Shape.chrysanthemum, _gold, 1.04),
    ];
    _shells = [
      for (final (i, (time, x, y, shape, color, scale)) in cues.indexed)
        _Shell(
          time,
          x,
          y,
          shape,
          color,
          scale,
          seed: 111 + i * 73,
          inner: i % 4 == 0 || i == 1,
        ),
    ];
  }

  static const double period = 12;
  late final List<_Shell> _shells;

  Vector3 draw(double time, ParticleBatch light, ParticleBatch smoke) {
    final active = <(_Shell, double, double)>[];
    final skyFlash = Vector3.zero();
    for (final shell in _shells) {
      final clock = (time - shell.start) % period;
      final age = clock - shell.ascent - _Shell.hang;
      if (clock < shell.ascent + _Shell.hang) {
        shell.drawAscent(clock, light);
      } else if (age < shell.style.life + shell.style.trail + 0.8) {
        shell.drawBreak(age, light);
      }
      if (age >= 0 && age < 5.7) {
        final flash = 1.5 * math.exp(-age * 12) + 0.40 * math.exp(-age * 1.55);
        active.add((shell, age, flash));
        skyFlash.addScaled(shell.color, flash * 0.24);
      }
    }

    for (final (shell, age, _) in active) {
      for (final (i, seed) in shell.smokeSeeds.indexed) {
        final center =
            shell.burst +
            seed +
            Vector3(
              age * 0.26,
              -age * 0.09 + math.sin(age * 1.2 + i) * 0.15,
              0,
            );
        center.z = -1.6 + i * 0.06;
        final tone = Vector3(0.073, 0.083, 0.15);
        for (final (other, _, energy) in active) {
          final distance = (other.burst - center).length2;
          tone.addScaled(other.color, energy * 0.64 / (1 + distance * 0.36));
        }
        final alpha =
            fadeBetween(0, 0.38, age) *
            (1 - fadeBetween(1.15, 5.7, age)) *
            0.26;
        final spread = 0.42 + (1 - math.exp(-age * 0.55)) * 1.05;
        smoke.glow(center, spread, spread * 0.61, tone, alpha);
      }
    }
    return skyFlash;
  }
}

class _Spark {
  _Spark(
    this.velocity,
    this.color,
    this.lifetime,
    this.index, [
    this.children = const [],
  ]);

  final Vector3 velocity, color;
  final double lifetime;
  final int index;
  final List<Vector3> children;
}

class _Shell {
  _Shell(
    this.start,
    double x,
    double y,
    this.shape,
    this.color,
    this.scale, {
    required int seed,
    required bool inner,
  }) : burst = Vector3(x, y, 1 + (seed % 7) * 0.06),
       pad = Vector3(x * 0.78 - 0.42, 0.12 + (seed % 3) * 0.17, 0.9),
       ascent = 0.78 + (seed % 5) * 0.049,
       style = _styles[shape]! {
    final rng = math.Random(seed);
    _sparks = [
      for (var i = 0; i < style.rays; i++)
        _makeSpark(i, style.rays, rng, color, 1, shape),
      if (inner)
        for (var i = 0; i < 24; i++)
          _makeSpark(i, 24, rng, _white, 0.43, _Shape.peony),
    ];
    smokeSeeds = [
      for (var i = 0; i < 5; i++)
        Vector3(
          (rng.nextDouble() - 0.5) * 1.9,
          (rng.nextDouble() - 0.5) * 0.87,
          0,
        ),
    ];
  }

  static const hang = 0.10;
  static const _splitAt = 0.53;
  final double start, ascent, scale;
  final _Shape shape;
  final Vector3 burst, pad, color;
  final _Style style;
  late final List<_Spark> _sparks;
  late final List<Vector3> smokeSeeds;

  _Spark _makeSpark(
    int index,
    int count,
    math.Random rng,
    Vector3 tone,
    double reach,
    _Shape kind,
  ) {
    final phase = rng.nextDouble();
    final band = (index + 0.5) / count * 2 - 1;
    final angle = index * 2.399963 + phase * 0.54;
    final radius = math.sqrt(1 - band * band);
    final direction = Vector3(
      math.cos(angle) * radius,
      math.sin(angle) * radius,
      band * 0.72,
    );
    if (kind == _Shape.ring) {
      final theta = (index + phase * 0.45) * math.pi * 2 / count;
      direction.setValues(
        math.cos(theta),
        0.66 * math.sin(theta) + 0.17 * math.cos(theta),
        0.38 * math.sin(theta),
      );
    }
    if (kind == _Shape.willow || kind == _Shape.palm) {
      direction.y = direction.y * (kind == _Shape.willow ? 0.51 : 0.80) + 0.32;
    }
    final velocity =
        direction *
        (style.speed * scale * reach * (0.79 + rng.nextDouble() * 0.34));
    final children = <Vector3>[];
    if (kind == _Shape.crossette) {
      for (var i = 0; i < 4; i++) {
        final turn = angle + i * math.pi / 2;
        children.add(
          Vector3(math.cos(turn), math.sin(turn), i.isEven ? 0.27 : -0.27) *
              (1.04 + phase * 0.22),
        );
      }
    }
    return _Spark(
      velocity,
      tone * (0.80 + rng.nextDouble() * 0.34),
      style.life * (0.72 + rng.nextDouble() * 0.37),
      index,
      children,
    );
  }

  Vector3 _shellPosition(double clock) {
    final t = (clock / ascent).clamp(0.0, 1.0);
    return Vector3(
      pad.x + (burst.x - pad.x) * t + math.sin(t * math.pi) * 0.37,
      pad.y + (burst.y - pad.y) * (2 * t - t * t),
      pad.z + (burst.z - pad.z) * t,
    );
  }

  void drawAscent(double clock, ParticleBatch light) {
    if (clock <= 0) return;
    final fade = 1 - fadeBetween(ascent, ascent + hang, clock);
    final past = math.max(0.0, clock - 0.34);
    final path = [
      for (var j = 0; j < 11; j++)
        _shellPosition(past + (clock - past) * j / 10),
    ];
    light.ribbon(path, _gold, [
      for (var j = 0; j < 11; j++) fade * (j / 10) * 2.3,
    ], 0.042);
    final head = path.last;
    light.glow(head, 0.090, 0.090, _white, (0.3 + fade) * 4.1);
    for (var i = 0; i < 6; i++) {
      final p =
          path[i] +
          Vector3(
            math.sin(i * 3.6 + clock * 3) * (6 - i) * 0.020,
            -(6 - i) * 0.032,
            0,
          );
      light.glow(p, 0.037, 0.037, _apricot, fade * i * 0.26);
    }
    light.glow(pad, 0.21, 0.15, _gold, math.exp(-clock * 12) * 2.8);
  }

  // Integrate acceleration + linear drag in closed form. A trail samples
  // the exact same trajectory at earlier times, without storing past frames.
  Vector3 _position(Vector3 origin, Vector3 velocity, double age) {
    final displacement = (1 - math.exp(-age * style.drag)) / style.drag;
    final fall = style.gravity * (age - displacement) / style.drag;
    return Vector3(
      origin.x + velocity.x * displacement,
      origin.y + velocity.y * displacement - fall,
      origin.z + velocity.z * displacement,
    );
  }

  void drawBreak(double age, ParticleBatch light) {
    if (age < 0.32) {
      light.glow(
        burst,
        0.52 + age,
        0.43 + age,
        color,
        math.exp(-age * 16) * 3.7,
      );
      light.glow(burst, 0.21, 0.21, _white, math.exp(-age * 27) * 9.8);
    }
    for (final spark in _sparks) {
      if (spark.children.isNotEmpty && age > _splitAt) {
        final origin = _position(burst, spark.velocity, _splitAt);
        final k = math.exp(-style.drag * _splitAt);
        final carry = spark.velocity * k
          ..y -= style.gravity * (1 - k) / style.drag;
        final childAge = age - _splitAt;
        for (final velocity in spark.children) {
          _drawSpark(
            light,
            origin,
            carry + velocity,
            _white * 0.27 + spark.color * 0.73,
            childAge,
            0.93,
            0.72,
            spark.index,
          );
        }
      } else {
        _drawSpark(
          light,
          burst,
          spark.velocity,
          spark.color,
          age,
          spark.lifetime,
          1,
          spark.index,
        );
      }
    }
  }

  void _drawSpark(
    ParticleBatch light,
    Vector3 origin,
    Vector3 velocity,
    Vector3 color,
    double age,
    double life,
    double scale,
    int index,
  ) {
    if (age <= 0 || age >= life + style.trail) return;
    final width = style.width * scale;
    double burning(double t) =>
        (1 - fadeBetween(life * 0.64, life, t)) *
        (0.49 + 0.51 * fadeBetween(0.0, 0.1, t));
    final past = math.max(0.0, age - style.trail);
    final points = <Vector3>[];
    final intensity = <double>[];
    for (var i = 0; i < 7; i++) {
      final f = i / 6;
      final a = past + (age - past) * f;
      points.add(_position(origin, velocity, a));
      intensity.add(burning(a) * f * 2.55);
    }
    final cool = fadeBetween(life * 0.47, life * 0.94, age);
    final tone = color * (1 - cool * 0.73) + _apricot * (cool * 0.73);
    light.ribbon(points, tone, intensity, width);
    light.glow(
      points.last,
      width * 2.34,
      width * 2.34,
      tone + _white * math.exp(-age * 7) * 0.7,
      burning(age) * 4.3,
    );

    if (shape == _Shape.willow || shape == _Shape.palm) {
      final flicker = math.sin(age * 65 + index * 17.31);
      final a = age - (0.32 + (index % 4) * 0.087);
      if (flicker > 0.58 && a > 0 && a < life) {
        final glint = _position(origin, velocity, a)..y -= 0.06;
        light.glow(glint, 0.042, 0.042, _gold, 4.6 * flicker * burning(a));
      }
    }
  }
}
