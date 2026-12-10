import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import 'street_mesh.dart';

class Petals {
  Petals() {
    final random = math.Random(113);
    final colors = Float32List(_count * 3 * 4);
    final normals = Float32List(_count * 3 * 3);
    for (var i = 0; i < _count; i++) {
      _seeds.add((
        x: random.nextDouble() * 7.4 - 3.7,
        z: random.nextDouble() * 28 - 1,
        phase: random.nextDouble(),
        size: 0.024 + random.nextDouble() * 0.033,
      ));
      final color = paint(i.isEven ? 0xF5AFC1 : 0xFFE5E8);
      for (var j = 0; j < 3; j++) {
        colors.setAll((i * 3 + j) * 4, color.storage);
        normals[(i * 3 + j) * 3 + 2] = -1;
      }
    }
    _mesh = MeshGeometry.fromArrays(
      positions: _positions,
      colors: colors,
      normals: normals,
      storage: GeometryStorage.updatable,
      bounds: Aabb3.minMax(Vector3(-5, 0, -2), Vector3(5, 7, 28)),
    );
    node = Node(
      name: 'Drifting blossoms',
      mesh: Mesh(_mesh, UnlitMaterial()..alphaMode = AlphaMode.blend),
    )..shadowCastingMode = ShadowCastingMode.off;
    update(0);
  }

  static const _count = 54;
  final _positions = Float32List(_count * 3 * 3);
  final _seeds = <({double x, double z, double phase, double size})>[];
  late final MeshGeometry _mesh;
  late final Node node;

  void update(double time) {
    for (var i = 0; i < _count; i++) {
      final seed = _seeds[i];
      final progress = (seed.phase + time * (0.11 + i % 5 * 0.011)) % 1;
      final phase = time * 1.55 + i * 1.7;
      final x = seed.x + math.sin(phase) * 0.45 + progress * 0.65;
      final y = 0.10 + (1 - progress) * 5.9;
      final z = seed.z + math.cos(phase * 0.66) * 0.55;
      final width = seed.size * (0.55 + math.cos(phase).abs() * 0.45);
      final tilt = math.sin(phase) * seed.size * 0.8;
      final offset = i * 9;
      _positions[offset] = x - width;
      _positions[offset + 1] = y + tilt;
      _positions[offset + 2] = z;
      _positions[offset + 3] = x + width;
      _positions[offset + 4] = y - tilt;
      _positions[offset + 5] = z;
      _positions[offset + 6] = x;
      _positions[offset + 7] = y - seed.size;
      _positions[offset + 8] = z + 0.014;
    }
    _mesh.updatePositions(_positions);
  }
}
