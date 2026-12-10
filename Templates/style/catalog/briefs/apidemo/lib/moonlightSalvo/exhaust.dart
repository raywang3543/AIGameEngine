import 'dart:math' as math;

import 'package:vector_math/vector_math.dart';

import 'particles.dart';

enum _Layer { core, flame, ember, smoke }

typedef _Grain = ({
  _Layer layer,
  double start,
  double life,
  double dx,
  double speed,
  double drift,
  double scale,
});

final _white = Vector3(1.0, 0.94, 0.73);
final _gold = Vector3(1.0, 0.58, 0.13);
final _orange = Vector3(1.0, 0.23, 0.035);
final _red = Vector3(0.62, 0.046, 0.014);
final _soot = Vector3(0.24, 0.19, 0.23);

/// The emitters stay on and are already populated on the first frame.
class Exhaust {
  Exhaust() {
    final rng = math.Random(3127);
    _jets = [
      for (var nozzle = 0; nozzle < 2; nozzle++)
        [
          for (final (layer, count, low, high, speed, spread) in const [
            (_Layer.core, 95, 0.064, 0.15, 8.1, 0.25),
            (_Layer.flame, 116, 0.19, 0.38, 5.9, 0.78),
            (_Layer.ember, 37, 0.28, 0.58, 4.25, 1.68),
            (_Layer.smoke, 28, 0.42, 0.71, 3.0, 1.12),
          ])
            for (var i = 0; i < count; i++)
              (
                layer: layer,
                start: (i + rng.nextDouble()) / count * _repeat,
                life: low + (high - low) * rng.nextDouble(),
                dx: (rng.nextDouble() - 0.5) * 0.15,
                speed: speed * (0.82 + rng.nextDouble() * 0.34),
                drift: (rng.nextDouble() * 2 - 1) * spread,
                scale: 0.77 + rng.nextDouble() * 0.55,
              ),
        ],
    ];
  }

  static const _repeat = 0.75;
  late final List<List<_Grain>> _jets;

  void draw(double time, ParticleBatch light, ParticleBatch smoke) {
    final rhythm = time * 2 * math.pi / _repeat;
    for (final (i, grains) in _jets.indexed) {
      final side = i == 0 ? -1.0 : 1.0;
      final x = side * 0.60;
      const y = -3.62;
      final pulse =
          0.97 +
          0.14 * math.sin(rhythm + i * 1.8) +
          0.07 * math.sin(rhythm * 3 - i);
      light.glow(Vector3(x, y - 0.03, 0.9), 0.28, 0.19, _gold, 1.38 * pulse);
      light.glow(
        Vector3(x + side * 0.15, y - 0.73, 0.65),
        0.37,
        0.57,
        _orange,
        0.29 * pulse,
      );
      for (final grain in grains) {
        final age = (time - grain.start) % _repeat;
        if (age >= grain.life) continue;
        final k = age / grain.life;
        final remaining = 1 - k;
        final fall = (1 - math.exp(-age * 2.7)) / 2.7;
        final position = Vector3(
          x + grain.dx + (grain.drift + side * 0.54) * fall,
          y -
              fall * grain.speed * pulse -
              (grain.layer == _Layer.smoke ? 0.62 : 0),
          0.7,
        );
        switch (grain.layer) {
          case _Layer.core:
            final hot = _white * remaining + _gold * k;
            light.glow(
              position,
              0.074 * grain.scale,
              (0.14 - 0.04 * k) * grain.scale,
              hot,
              0.9 * remaining,
            );
          case _Layer.flame:
            final cool = fadeBetween(0.12, 0.90, k);
            final color = _gold * (1 - cool) + _red * cool;
            final width = (0.089 + k * 0.12) * grain.scale;
            light.glow(position, width, width * 1.53, color, 0.57 * remaining);
          case _Layer.ember:
            final color = _gold * remaining + _orange * k;
            final tail =
                position +
                Vector3(-grain.drift * 0.052, (0.12 - 0.055 * k) * pulse, 0);
            light.ribbon(
              [tail, position],
              color,
              [0.0, remaining * 2.8],
              0.020 * grain.scale,
            );
          case _Layer.smoke:
            position.z = -0.6;
            final width = (0.17 + 0.36 * k) * grain.scale;
            final alpha = fadeBetween(0.0, 0.18, k) * remaining * 0.17;
            smoke.glow(
              position,
              width,
              width * 0.74,
              _soot * (0.44 + remaining * 0.31),
              alpha,
            );
        }
      }
    }
  }
}
