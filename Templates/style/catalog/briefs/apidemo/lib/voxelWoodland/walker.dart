// First-person camera and collision conventions adapted from Dashcraft
// (5733a1bd6bd3), MIT. See DASHCRAFT_LICENSE.md.
import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'dashcraft/voxel/chunk.dart';
import 'dashcraft/world/chunk_pos.dart';
import 'dashcraft/world/world.dart';

class WoodlandWalker {
  WoodlandWalker(this._world) {
    // The adjacent column near Dashcraft's spawn keeps the view clear of leaves.
    const spawnX = 9, spawnZ = 8;
    final ground = _world.generator.columnHeight(spawnX, spawnZ);
    position = vm.Vector3(spawnX + 0.5, ground + 1.0, spawnZ + 0.5);
    _placeCamera();
  }

  static const _width = 0.3;
  static const _height = 1.8;
  static const _eyeHeight = 1.62;
  static const _walkSpeed = 5.0;
  static const _gravity = 28.0;
  static const _pitchLimit = 1.5;
  static const _epsilon = 0.0001;

  final World _world;
  final camera = PerspectiveCamera(fovRadiansY: 70 * math.pi / 180);
  late final vm.Vector3 position;
  double _yaw = 0;
  double _pitch = 0;
  double _fallSpeed = 0;

  vm.Vector3 get eyePosition =>
      vm.Vector3(position.x, position.y + _eyeHeight, position.z);
  vm.Vector3 get viewDirection => vm.Vector3(
    -math.sin(_yaw) * math.cos(_pitch),
    math.sin(_pitch),
    -math.cos(_yaw) * math.cos(_pitch),
  );

  void update(
    double dt, {
    required int forward,
    required int strafe,
    required int yaw,
    required int pitch,
  }) {
    if (dt <= 0) return;
    _yaw += yaw * 1.55 * dt;
    _pitch = (_pitch + pitch * 1.15 * dt).clamp(-_pitchLimit, _pitchLimit);

    if (forward != 0 || strafe != 0) {
      final pace =
          _walkSpeed * dt / math.sqrt(forward * forward + strafe * strafe);
      final sine = math.sin(_yaw), cosine = math.cos(_yaw);
      _moveHorizontally((-sine * forward - cosine * strafe) * pace, 0.0);
      _moveHorizontally(0.0, (-cosine * forward + sine * strafe) * pace);
    }

    final ground = _groundBelow();
    if (ground != null) {
      position.y = ground;
      _fallSpeed = 0;
    } else {
      _fallSpeed = math.min(_fallSpeed + _gravity * dt, 60.0);
      _fall(_fallSpeed * dt);
    }
    _placeCamera();
  }

  void _placeCamera() {
    final eye = eyePosition;
    camera
      ..position = eye
      ..target = eye + viewDirection;
  }

  void _moveHorizontally(double dx, double dz) {
    if (dx == 0 && dz == 0) return;
    final x = position.x + dx, z = position.z + dz;
    if (!_world.isLoaded(
      ChunkPos(x.floor() >> kChunkBits, 0, z.floor() >> kChunkBits),
    )) {
      return;
    }
    final y = position.y;
    if (_overlaps(x, y, z)) {
      // A full voxel is one metre high. Step onto it when there is headroom
      // so walking does not rely on the original game's jump key.
      if (_groundBelow() == null ||
          _overlaps(position.x, y + 1.0, position.z) ||
          _overlaps(x, y + 1.0, z) ||
          _floorContact(x, y + 1.0, z) == null) {
        return;
      }
      position.y = y + 1.0;
    }
    position
      ..x = x
      ..z = z;
  }

  void _fall(double distance) {
    // Substeps keep the feet from tunneling through voxel floors on a fall.
    final steps = math.max(1, (distance / 0.24).ceil());
    final step = distance / steps;
    for (var i = 0; i < steps; i++) {
      final next = position.y - step;
      if (_overlaps(position.x, next, position.z)) {
        position.y = next.floorToDouble() + 1.0;
        _fallSpeed = 0;
        return;
      }
      position.y = next;
    }
  }

  double? _groundBelow() => _floorContact(position.x, position.y, position.z);

  double? _floorContact(double x, double feet, double z) {
    final cell = (feet - 0.10).floor();
    return _solidAcrossFootprint(x, z, cell) ? cell + 1.0 : null;
  }

  bool _overlaps(double x, double y, double z) {
    final y0 = y.floor(), y1 = (y + _height - _epsilon).floor();
    for (var wy = y0; wy <= y1; wy++) {
      if (_solidAcrossFootprint(x, z, wy)) return true;
    }
    return false;
  }

  bool _solidAcrossFootprint(double x, double z, int y) {
    final x0 = (x - _width).floor(), x1 = (x + _width - _epsilon).floor();
    final z0 = (z - _width).floor(), z1 = (z + _width - _epsilon).floor();
    for (var wz = z0; wz <= z1; wz++) {
      for (var wx = x0; wx <= x1; wx++) {
        if (_world.isCollidableWorld(wx, y, wz)) return true;
      }
    }
    return false;
  }
}
