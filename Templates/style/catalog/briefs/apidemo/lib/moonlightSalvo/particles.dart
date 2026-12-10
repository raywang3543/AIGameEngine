import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

/// Streams view-aligned glows and ribbon trails into one mesh per blend mode.
class ParticleBatch {
  ParticleBatch(Material material, {required int capacity})
    : _position = Float32List(capacity * 3),
      _normal = Float32List(capacity * 3),
      _uv = Float32List(capacity * 2),
      _color = Float32List(capacity * 4),
      _index = Uint32List(capacity * 3) {
    for (var i = 2; i < _normal.length; i += 3) {
      _normal[i] = 1;
    }
    _geometry = MeshGeometry.fromArrays(
      positions: Float32List(0),
      indices: const [],
      storage: GeometryStorage.updatable,
    );
    node = Node(mesh: Mesh(_geometry, material))..raycastable = false;
  }

  final Float32List _position, _normal, _uv, _color;
  final Uint32List _index;
  late final MeshGeometry _geometry;
  late final Node node;
  int _vertices = 0;
  int _indices = 0;

  void begin() {
    _vertices = 0;
    _indices = 0;
  }

  void commit() {
    node.visible = _indices > 0;
    if (_indices == 0) return;
    _geometry.rebuild(
      positions: Float32List.sublistView(_position, 0, _vertices * 3),
      normals: Float32List.sublistView(_normal, 0, _vertices * 3),
      texCoords: Float32List.sublistView(_uv, 0, _vertices * 2),
      colors: Float32List.sublistView(_color, 0, _vertices * 4),
      indices: Uint32List.sublistView(_index, 0, _indices),
    );
  }

  void glow(
    Vector3 p,
    double width,
    double height,
    Vector3 color,
    double opacity,
  ) {
    if (opacity <= 0 || !_fits(4, 6)) return;
    final base = _vertices;
    _vertex(p.x - width, p.y - height, p.z, 0, 2, color, opacity);
    _vertex(p.x + width, p.y - height, p.z, 1, 2, color, opacity);
    _vertex(p.x - width, p.y + height, p.z, 0, 3, color, opacity);
    _vertex(p.x + width, p.y + height, p.z, 1, 3, color, opacity);
    _quad(base);
  }

  void ribbon(
    List<Vector3> points,
    Vector3 color,
    List<double> opacity,
    double width,
  ) {
    final count = points.length;
    if (!_fits(count * 2, (count - 1) * 6)) return;
    final base = _vertices;
    for (var i = 0; i < count; i++) {
      final p = points[i];
      final before = points[math.max(0, i - 1)];
      final after = points[math.min(count - 1, i + 1)];
      final dx = after.x - before.x;
      final dy = after.y - before.y;
      final along = i / (count - 1);
      final span =
          width *
          (0.30 + 0.70 * along) /
          math.sqrt(dx * dx + dy * dy + 0.000001);
      _vertex(
        p.x - dy * span,
        p.y + dx * span,
        p.z,
        0,
        along,
        color,
        opacity[i],
      );
      _vertex(
        p.x + dy * span,
        p.y - dx * span,
        p.z,
        1,
        along,
        color,
        opacity[i],
      );
      if (i < count - 1) _quad(base + i * 2);
    }
  }

  bool _fits(int vertices, int indices) =>
      (_vertices + vertices) * 3 <= _position.length &&
      _indices + indices <= _index.length;

  void _vertex(
    double x,
    double y,
    double z,
    double u,
    double v,
    Vector3 color,
    double opacity,
  ) {
    final i = _vertices++;
    _position[i * 3] = x;
    _position[i * 3 + 1] = y;
    _position[i * 3 + 2] = z;
    _uv[i * 2] = u;
    _uv[i * 2 + 1] = v;
    _color[i * 4] = color.x;
    _color[i * 4 + 1] = color.y;
    _color[i * 4 + 2] = color.z;
    _color[i * 4 + 3] = opacity;
  }

  void _quad(int base) {
    _index[_indices++] = base;
    _index[_indices++] = base + 1;
    _index[_indices++] = base + 2;
    _index[_indices++] = base + 2;
    _index[_indices++] = base + 1;
    _index[_indices++] = base + 3;
  }
}

double fadeBetween(double start, double end, double value) {
  final x = ((value - start) / (end - start)).clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}
