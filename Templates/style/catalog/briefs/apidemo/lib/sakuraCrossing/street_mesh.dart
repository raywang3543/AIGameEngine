import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

Vector4 paint(int rgb, {bool blossom = false}) {
  double linear(int shift) {
    final value = ((rgb >> shift) & 255) / 255;
    return value <= 0.04045
        ? value / 12.92
        : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  }

  return Vector4(linear(16), linear(8), linear(0), blossom ? 0.5 : 1);
}

/// Accumulates pieces that share the street material into a single draw.
class StreetMesh {
  final _builder = GeometryBuilder(deduplicate: false);
  final _blossoms = GeometryBuilder(deduplicate: false);
  final _glass = GeometryBuilder(deduplicate: false);

  MeshGeometry build() => _builder.build(retainCpuData: false);

  MeshGeometry buildBlossoms() => _blossoms.build(retainCpuData: false);

  MeshGeometry buildGlass() => _glass.build(retainCpuData: false);

  void glaze(
    double x,
    double z,
    double side,
    double bottom,
    double top,
    double width,
  ) {
    final left = z + side * width * 0.5;
    final right = z - side * width * 0.5;
    final color = paint(0x9DC0D4)..w = 0.22;
    _addQuad(
      _glass,
      Vector3(x, top, left),
      Vector3(x, top, right),
      Vector3(x, bottom, right),
      Vector3(x, bottom, left),
      color,
    );
    final shine = paint(0xF2F8FF)..w = 0.16;
    final offset = side * width;
    _addQuad(
      _glass,
      Vector3(x - side * 0.005, top, z + offset * 0.25),
      Vector3(x - side * 0.005, top, z + offset * 0.09),
      Vector3(x - side * 0.005, bottom, z + offset * 0.30),
      Vector3(x - side * 0.005, bottom, z + offset * 0.44),
      shine,
    );
  }

  GeometryBuilder _surface(Vector4 color) =>
      color.w < 0.75 ? _blossoms : _builder;

  Vector4 _opaquePaint(Vector4 color) {
    // Alpha tags high-key foliage for batching, but the material is opaque.
    return color.w == 1 ? color : Vector4(color.x, color.y, color.z, 1);
  }

  void triangle(Vector3 a, Vector3 b, Vector3 c, Vector4 color) {
    final builder = _surface(color)
      ..color(_opaquePaint(color))
      ..normal((b - a).cross(c - a).normalized());
    builder.addTriangle(
      builder.addVertex(a),
      builder.addVertex(b),
      builder.addVertex(c),
    );
  }

  void quad(Vector3 a, Vector3 b, Vector3 c, Vector3 d, Vector4 color) {
    _addQuad(_surface(color), a, b, c, d, _opaquePaint(color));
  }

  void _addQuad(
    GeometryBuilder builder,
    Vector3 a,
    Vector3 b,
    Vector3 c,
    Vector3 d,
    Vector4 color,
  ) {
    builder
      ..color(color)
      ..normal((b - a).cross(c - a).normalized());
    final first = builder.addVertex(a);
    final second = builder.addVertex(b);
    final third = builder.addVertex(c);
    final fourth = builder.addVertex(d);
    builder
      ..addTriangle(first, second, third)
      ..addTriangle(first, third, fourth);
  }

  void box(
    double x,
    double y,
    double z,
    double width,
    double height,
    double depth,
    Vector4 color,
  ) {
    final x0 = x - width * 0.5;
    final x1 = x + width * 0.5;
    final y0 = y;
    final y1 = y + height;
    final z0 = z - depth * 0.5;
    final z1 = z + depth * 0.5;
    final a = Vector3(x0, y0, z0);
    final b = Vector3(x1, y0, z0);
    final c = Vector3(x1, y0, z1);
    final d = Vector3(x0, y0, z1);
    final e = Vector3(x0, y1, z0);
    final f = Vector3(x1, y1, z0);
    final g = Vector3(x1, y1, z1);
    final h = Vector3(x0, y1, z1);
    quad(e, h, g, f, color);
    quad(a, b, c, d, color);
    quad(a, e, f, b, color);
    quad(b, f, g, c, color);
    quad(c, g, h, d, color);
    quad(d, h, e, a, color);
  }

  void tube(
    Vector3 start,
    Vector3 end,
    double base,
    double tip,
    Vector4 color,
  ) {
    final axis = (end - start).normalized();
    final a = axis
        .cross(axis.y.abs() > 0.9 ? Vector3(1, 0, 0) : Vector3(0, 1, 0))
        .normalized();
    final b = axis.cross(a);
    const sides = 8;
    Vector3 radial(int i) {
      final angle = i * 2 * math.pi / sides;
      return a * math.cos(angle) + b * math.sin(angle);
    }

    for (var i = 0; i < sides; i++) {
      final p = radial(i);
      final q = radial(i + 1);
      quad(
        start + p * base,
        start + q * base,
        end + q * tip,
        end + p * tip,
        color,
      );
    }
  }

  void ellipsoid(
    Vector3 center,
    Vector3 radii,
    List<Vector4> colors, {
    int sides = 10,
    int bands = 5,
    math.Random? random,
  }) {
    final bottom = center - Vector3(0, radii.y, 0);
    final top = center + Vector3(0, radii.y, 0);
    final rings = List.generate(bands - 1, (row) {
      final altitude = math.pi * (row + 1) / bands - math.pi / 2;
      return List.generate(sides, (col) {
        final angle = (col + (row.isOdd ? 0.5 : 0)) * 2 * math.pi / sides;
        final edge = random == null ? 1.0 : 0.86 + random.nextDouble() * 0.25;
        return center +
            Vector3(
              radii.x * math.cos(altitude) * math.cos(angle) * edge,
              radii.y * math.sin(altitude),
              radii.z * math.cos(altitude) * math.sin(angle) * edge,
            );
      });
    });
    for (var col = 0; col < sides; col++) {
      final next = (col + 1) % sides;
      triangle(bottom, rings.first[col], rings.first[next], colors.first);
      for (var row = 0; row < rings.length - 1; row++) {
        final lower = rings[row];
        final upper = rings[row + 1];
        final color = colors[(row + col % 2).clamp(0, colors.length - 1)];
        triangle(lower[col], upper[col], lower[next], color);
        triangle(lower[next], upper[col], upper[next], color);
      }
      triangle(rings.last[col], top, rings.last[next], colors.last);
    }
  }
}
