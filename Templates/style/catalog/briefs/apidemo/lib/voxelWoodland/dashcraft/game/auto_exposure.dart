import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import '../world/voxel_raycast.dart';
import '../world/world.dart';

/// Eye-adaptation style automatic exposure.
///
/// Estimates how bright the view is by casting a small fan of rays through
/// the voxel grid across the camera frustum. A ray that escapes to the sky is
/// bright (with a strong boost when it points near an unoccluded sun), a ray
/// that lands on a sunlit surface is mid, and a ray that lands in shadow is
/// dark, so forests, caves, and sun-facing views each meter differently. The
/// estimate drives a target multiplier on the user's base exposure, and the
/// applied [factor] eases toward it exponentially (faster when the scene gets
/// brighter, slower when it gets darker, like eyes), so there are never
/// discontinuities even though the probe itself runs at a low rate.
class AutoExposureController {
  /// The smoothed multiplier to apply on top of the base exposure.
  double factor = 1.0;

  /// Compensation strength. 0 leaves exposure fixed; 1 fully normalizes the
  /// metered brightness to the reference.
  double strength = 0.55;

  /// Adaptation speed in blends per second when the scene darkens (exposure
  /// rising); higher is faster. Brightening adapts a few times faster, like
  /// eyes.
  double speed = 0.7;

  /// Clamp range for [factor].
  double minFactor = 0.55;
  double maxFactor = 2.2;

  /// Metered brightness of the "reference" view the base exposure was tuned
  /// on (roughly half sky, half sunlit ground), so such views keep it.
  static const double _reference = 0.85;

  /// Probe rate. The fan is cheap, and 30 Hz keeps the target fresh enough
  /// that even a very fast adaptation speed reads smoothly.
  static const double _probeInterval = 1.0 / 30.0;

  /// Ray fan shape: _gridX * _gridY primary rays across the frustum.
  static const int _gridX = 5;
  static const int _gridY = 3;
  static const double _maxDistance = 48.0;

  // Approximate frustum half-angle tangents (the exact FOV hardly matters
  // for metering).
  static const double _tanHalfY = 0.58; // ~60 degree vertical FOV
  static const double _tanHalfX = 0.98; // ~16:9 aspect

  double _sinceProbe = _probeInterval;
  double _target = 1.0;

  /// Advances the controller and returns the current smoothed [factor].
  double update(
    double dt,
    World world,
    vm.Vector3 eye,
    vm.Vector3 forward,
    vm.Vector3 sunDirection,
  ) {
    _sinceProbe += dt;
    if (_sinceProbe >= _probeInterval) {
      _sinceProbe = 0.0;
      final brightness = _meter(world, eye, forward, sunDirection);
      final ideal = _reference / math.max(brightness, 0.05);
      _target = math
          .pow(ideal, strength)
          .toDouble()
          .clamp(minFactor, maxFactor);
    }
    // Exponential ease toward the target. Adapting down (scene got brighter)
    // runs faster than adapting up (scene got darker).
    final rate = _target < factor ? speed * 3.0 : speed;
    final blend = 1.0 - math.exp(-dt * rate);
    factor += (_target - factor) * blend;
    return factor;
  }

  /// Meters the view's brightness with the ray fan. Returns roughly 0.2 (a
  /// cave or deep shade) to 1.0 (open sky), plus a glare term that can push a
  /// sun-facing view well above 1.
  double _meter(
    World world,
    vm.Vector3 eye,
    vm.Vector3 forward,
    vm.Vector3 sunDirection,
  ) {
    final fwd = forward.normalized();
    // Roll-free camera basis (matches the player camera).
    var right = vm.Vector3(0, 1, 0).cross(fwd);
    if (right.length2 < 1e-6) right = vm.Vector3(1, 0, 0);
    right.normalize();
    final up = fwd.cross(right)..normalize();
    final sun = sunDirection.normalized();
    final sunUp = sun.y > 0.0;

    var total = 0.0;
    for (var j = 0; j < _gridY; j++) {
      // Offsets in (-1, 1), cell centers.
      final v = ((j + 0.5) / _gridY) * 2.0 - 1.0;
      for (var i = 0; i < _gridX; i++) {
        final u = ((i + 0.5) / _gridX) * 2.0 - 1.0;
        final dir =
            (fwd + right.scaled(u * _tanHalfX) + up.scaled(v * _tanHalfY))
                .normalized();
        final hit = raycastVoxel(world, eye, dir, _maxDistance);
        if (hit == null) {
          // Sky. Rays pointing near an unoccluded sun add glare.
          var sample = 1.0;
          if (sunUp) {
            final d = math.max(dir.dot(sun), 0.0);
            sample += 6.0 * math.pow(d, 24.0);
          }
          total += sample;
          continue;
        }
        // Surface: offset off the entered face and ask whether the sun
        // reaches it. A hit with no entry face (ray began inside a block)
        // counts as fully enclosed.
        if (!sunUp || (hit.nx == 0 && hit.ny == 0 && hit.nz == 0)) {
          total += 0.18;
          continue;
        }
        final surface = vm.Vector3(
          hit.x + 0.5 + hit.nx * 0.6,
          hit.y + 0.5 + hit.ny * 0.6,
          hit.z + 0.5 + hit.nz * 0.6,
        );
        final lit = raycastVoxel(world, surface, sun, _maxDistance) == null;
        total += lit ? 0.72 : 0.22;
      }
    }
    return total / (_gridX * _gridY);
  }
}
