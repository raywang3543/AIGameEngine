import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

/// Batches the horizontal ripple quads and camera-facing streaks in one mesh.
class Splash {
  Splash(PreprocessedMaterial material, {required int maxImpacts}) {
    final quads = maxImpacts * (_dropletCount + 2);
    _positions = Float32List(quads * 4 * 3);
    _normals = Float32List(quads * 4 * 3);
    _uvs = Float32List(quads * 4 * 2);
    _colors = Float32List(quads * 4 * 4);
    _indices = Uint32List(quads * 6);
    for (var i = 0; i < quads; i++) {
      final vertex = i * 4;
      _indices.setAll(i * 6, [
        vertex,
        vertex + 1,
        vertex + 2,
        vertex,
        vertex + 2,
        vertex + 3,
      ]);
      for (var corner = 0; corner < 4; corner++) {
        _normals[(vertex + corner) * 3 + 1] = 1;
      }
    }
    _geometry = MeshGeometry.fromArrays(
      positions: Float32List.sublistView(_positions, 0, 12),
      normals: Float32List.sublistView(_normals, 0, 12),
      indices: Uint32List.sublistView(_indices, 0, 6),
      storage: GeometryStorage.updatable,
      bounds: Aabb3.minMax(Vector3(-8, 0, -1), Vector3(8, 8, 8)),
    );
    node = Node(name: 'Ripples and spray', mesh: Mesh(_geometry, material))
      ..visible = false;
    final random = math.Random(91);
    _velocities = List.generate(_dropletCount, (i) {
      final angle = (i + random.nextDouble()) * 2 * math.pi / _dropletCount;
      final speed = 0.55 + random.nextDouble() * 1.85;
      return Vector3(
        speed * math.cos(angle),
        1.35 + random.nextDouble() * 1.75,
        speed * math.sin(angle),
      );
    });
  }

  static const _dropletCount = 12;
  late final Node node;
  late final MeshGeometry _geometry;
  late final List<Vector3> _velocities;
  final _blue = Vector3(0.55, 0.85, 1.8);
  final _gold = Vector3(2.0, 0.97, 0.26);
  late final Float32List _positions, _normals, _uvs, _colors;
  late final Uint32List _indices;
  int _quads = 0;

  void begin() => _quads = 0;

  void trail(
    Vector3 star,
    double drift,
    double progress,
    Vector3 viewDirection,
  ) {
    final head = star + Vector3(0, 0.11, 0);
    final tail = head + Vector3(-drift * 0.15, 0.35 + progress * 0.58, 0);
    _streak(tail, head, 0.065, _gold, 0.48, viewDirection);
  }

  void impact(Vector3 at, double age, Vector3 viewDirection) {
    if (age >= 0.9) return;
    _ring(at, age / 0.9, 1.35, 0.84);
    if (age < 0.6) _ring(at, age / 0.6, 0.69, 0.62);

    const sprayLife = 0.55;
    if (age >= sprayLife) return;
    for (final velocity in _velocities) {
      final head = _dropletPosition(at, velocity, age);
      if (head.y <= at.y) continue;
      final tail = _dropletPosition(at, velocity, math.max(0, age - 0.045));
      _streak(
        tail,
        head,
        0.023,
        _blue,
        1.15 * (1 - age / sprayLife),
        viewDirection,
      );
    }
  }

  Vector3 _dropletPosition(Vector3 origin, Vector3 velocity, double age) {
    return origin + velocity * age - Vector3(0, 4.5 * age * age, 0);
  }

  void _ring(Vector3 at, double progress, double radius, double brightness) {
    final ease = 1 - (1 - progress) * (1 - progress);
    final size = 0.11 + (radius - 0.11) * ease;
    final x = Vector3(size, 0, 0);
    final z = Vector3(0, 0, size);
    _quad(
      at - x - z,
      at + x - z,
      at + x + z,
      at - x + z,
      0,
      _blue,
      brightness * (1 - progress),
    );
  }

  void _streak(
    Vector3 tail,
    Vector3 head,
    double width,
    Vector3 color,
    double brightness,
    Vector3 viewDirection,
  ) {
    final side = (head - tail).cross(viewDirection)..normalize();
    side.scale(width);
    _quad(
      tail - side,
      tail + side,
      head + side,
      head - side,
      2,
      color,
      brightness,
    );
  }

  void _quad(
    Vector3 a,
    Vector3 b,
    Vector3 c,
    Vector3 d,
    double band,
    Vector3 color,
    double brightness,
  ) {
    final vertex = _quads++ * 4;
    _vertex(vertex, a, 0, band, color, brightness);
    _vertex(vertex + 1, b, 1, band, color, brightness);
    _vertex(vertex + 2, c, 1, band + 1, color, brightness);
    _vertex(vertex + 3, d, 0, band + 1, color, brightness);
  }

  void _vertex(
    int index,
    Vector3 point,
    double u,
    double v,
    Vector3 color,
    double brightness,
  ) {
    _positions.setAll(index * 3, point.storage);
    _uvs[index * 2] = u;
    _uvs[index * 2 + 1] = v;
    final offset = index * 4;
    _colors[offset] = color.x;
    _colors[offset + 1] = color.y;
    _colors[offset + 2] = color.z;
    _colors[offset + 3] = brightness;
  }

  void commit() {
    node.visible = _quads > 0;
    if (!node.visible) return;
    final vertices = _quads * 4;
    _geometry.rebuild(
      positions: Float32List.sublistView(_positions, 0, vertices * 3),
      normals: Float32List.sublistView(_normals, 0, vertices * 3),
      texCoords: Float32List.sublistView(_uvs, 0, vertices * 2),
      colors: Float32List.sublistView(_colors, 0, vertices * 4),
      indices: Uint32List.sublistView(_indices, 0, _quads * 6),
    );
  }
}
