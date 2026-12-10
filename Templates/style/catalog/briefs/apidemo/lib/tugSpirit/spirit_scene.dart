import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

class SpiritScene {
  SpiritScene._(
    this.scene,
    this._material,
    this._skin,
    this._body,
    this._embers,
  );

  final Scene scene;
  final PreprocessedMaterial _material;
  final _Skin _skin;
  final Node _body;
  final List<Node> _embers;
  final camera = OrthographicCamera(
    projection: OrthographicProjection(
      size: OrthographicSize.contain(4.2, 3.7),
    ),
  );

  Vector3? _anchor;
  Vector3? _contact;
  Vector3 _drag = Vector3.zero();
  double _accumulator = 0;
  double _expression = 0;
  bool _deforming = false;

  static Future<SpiritScene> load() async {
    await Scene.initializeStaticResources();
    final material = await loadFmatMaterial('lib/tugSpirit/amber.fmat');
    final skin = _Skin();
    final body = Node(
      name: 'Amber spirit',
      mesh: Mesh(skin.geometry, material),
    );
    final scene = Scene()..add(body);
    scene.postProcess.bloom
      ..enabled = true
      ..threshold = 0.9
      ..intensity = 0.27;

    final mote = SphereGeometry(radius: 1, segments: 12, rings: 8);
    final gold = UnlitMaterial()..baseColorFactor = Vector4(2.6, 1.08, 0.32, 1);
    final mint = UnlitMaterial()..baseColorFactor = Vector4(0.42, 1.7, 1.12, 1);
    final embers = List.generate(9, (i) {
      final node = Node(
        name: 'Mote',
        mesh: Mesh(mote, i % 4 == 0 ? mint : gold),
      );
      node.raycastable = false;
      scene.add(node);
      return node;
    });
    final spirit = SpiritScene._(scene, material, skin, body, embers);
    try {
      await scene.warmUp([RenderView(camera: spirit.camera)]);
      return spirit;
    } catch (_) {
      scene.dispose();
      rethrow;
    }
  }

  bool grab(Offset point, Size size) {
    final ray = camera.screenPointToRay(point, size);
    final hit = scene.raycast(ray, where: (node) => node == _body);
    final uv = hit?.uv;
    if (hit == null || uv == null) return false;

    // The mesh stores the original sphere's XY in its UVs, so the hit can
    // grab the same patch even while the surface is still settling.
    final x = uv.x * 2 - 1;
    final y = uv.y * 2 - 1;
    final z = -math.sqrt(math.max(0.0, 1 - x * x - y * y));
    _contact = Vector3(x, y, z)..normalize();
    _anchor = hit.worldPoint;
    _drag.setZero();
    _deforming = true;
    return true;
  }

  void drag(Offset point, Size size) {
    final anchor = _anchor;
    if (anchor == null) return;
    final ray = camera.screenPointToRay(point, size);
    // Intersect a fixed camera-facing plane through the original hit.
    final distance = (anchor.z - ray.origin.z) / ray.direction.z;
    _drag = ray.origin + ray.direction * distance - anchor;
    final length = _drag.length;
    if (length > 1.68) _drag.scale(1.68 / length);
  }

  void release() {
    _contact = null;
    _anchor = null;
  }

  void update(Duration elapsed, double dt) {
    final seconds = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final contact = _contact;
    final reach = _drag.length;
    final blend = _smooth(((reach - 0.10) / 0.43).clamp(0.0, 1.0));
    final targetExpression = contact == null ? 0.0 : 0.32 + 0.68 * blend;
    _expression += (targetExpression - _expression) * (1 - math.exp(-dt * 15));

    // Keep the body steady under the pointer. Return to floating gradually.
    final wanted = contact == null
        ? 0.04 + math.sin(seconds * 2.25) * 0.075
        : _body.position.y;
    _body.position = Vector3(
      0,
      _body.position.y + (wanted - _body.position.y) * (1 - math.exp(-dt * 6)),
      0,
    );

    if (_deforming) {
      const step = 1 / 120;
      _accumulator += dt.clamp(0.0, 0.05);
      if (_accumulator >= step) {
        while (_accumulator >= step) {
          _skin.step(step, contact, _drag, blend);
          _accumulator -= step;
        }
        if (contact == null && _skin.settle()) {
          _deforming = false;
          _accumulator = 0;
        }
        _skin.write();
      }
    }

    // Surface marks use the same rest coordinates as the picking UVs.
    final blinkDistance = ((seconds + 1.4) % 4.8 - 2.4).abs();
    final blink = contact == null
        ? math.max(0.0, 1 - blinkDistance / 0.10)
        : 0.0;
    _material.parameters
      ..setFloat('time', seconds)
      ..setFloat('strain', _expression)
      ..setFloat('blink', blink);

    for (var i = 0; i < _embers.length; i++) {
      final phase = seconds * (0.19 + (i % 3) * 0.05) + i * 2.399;
      final radius = 1.33 + (i % 4) * 0.24;
      final size =
          (0.011 + (i % 4) * 0.005) * (0.82 + 0.18 * math.sin(phase * 3));
      _embers[i].localTransform = Matrix4.compose(
        Vector3(
          math.cos(phase) * radius,
          math.sin(phase) * (0.66 + i * 0.043),
          math.sin(phase + i) * 0.6,
        ),
        Quaternion.identity(),
        Vector3.all(size),
      );
    }
  }
}

double _smooth(double t) => t * t * (3 - 2 * t);

class _Skin {
  _Skin() {
    final directions = <Vector3>[Vector3(0, 1, 0)];
    const segments = 64;
    const rings = 40;
    for (var ring = 1; ring < rings; ring++) {
      final phi = math.pi * ring / rings;
      for (var segment = 0; segment < segments; segment++) {
        final theta = 2 * math.pi * segment / segments;
        directions.add(
          Vector3(
            math.sin(phi) * math.cos(theta),
            math.cos(phi),
            math.sin(phi) * math.sin(theta),
          ),
        );
      }
    }
    final bottom = directions.length;
    directions.add(Vector3(0, -1, 0));
    for (var segment = 0; segment < segments; segment++) {
      final next = (segment + 1) % segments;
      _indices.addAll([0, 1 + next, 1 + segment]);
      for (var ring = 0; ring < rings - 2; ring++) {
        final row = 1 + ring * segments;
        final a = row + segment;
        final b = row + next;
        _indices.addAll([a, b, a + segments, b, b + segments, a + segments]);
      }
      final last = bottom - segments;
      _indices.addAll([last + segment, last + next, bottom]);
    }

    _rest = [for (final direction in directions) _shape(direction)];
    _uv = Float32List.fromList([
      for (final d in directions) ...[(d.x + 1) / 2, (d.y + 1) / 2],
    ]);
    _colors = Float32List.fromList([
      for (final d in directions) ...[
        (d.x + 1) / 2,
        (d.y + 1) / 2,
        (d.z + 1) / 2,
        1.0,
      ],
    ]);
    _weights = [for (final direction in directions) _weightsAt(direction)];
    _positions = Float32List(_rest.length * 3);
    _fillPositions();
    geometry = MeshGeometry.fromArrays(
      positions: _positions,
      texCoords: _uv,
      colors: _colors,
      indices: _indices,
      storage: GeometryStorage.updatable,
    );
  }

  static const _golden = 1.618033988749895;
  static final _directions = [
    for (final a in [-1.0, 1.0])
      for (final b in [-_golden, _golden]) ...[
        Vector3(a, b, 0)..normalize(),
        Vector3(0, a, b)..normalize(),
        Vector3(b, 0, a)..normalize(),
      ],
  ];
  static final _neighbors = [
    for (var i = 0; i < _directions.length; i++)
      [
        for (var j = 0; j < _directions.length; j++)
          if (j != i && _directions[i].dot(_directions[j]) > 0.4) j,
      ],
  ];

  final _offsets = List.generate(_directions.length, (_) => Vector3.zero());
  final _velocities = List.generate(_directions.length, (_) => Vector3.zero());
  final _forces = List.generate(_directions.length, (_) => Vector3.zero());
  final _indices = <int>[];
  late final List<Vector3> _rest;
  late final List<List<double>> _weights;
  late final Float32List _uv, _colors, _positions;
  late final MeshGeometry geometry;

  static Vector3 _shape(Vector3 d) {
    final crown = math.pow(math.max(0.0, d.y), 5).toDouble();
    final width = 0.94 - 0.20 * d.y;
    return Vector3(
      d.x * width + 0.18 * crown,
      d.y * 1.03 + 0.11 * crown,
      d.z * width * 0.95,
    );
  }

  static double _influence(Vector3 a, Vector3 b, double sharpness) =>
      math.exp(sharpness * (a.dot(b) - 1));

  static List<double> _weightsAt(Vector3 direction) {
    final weights = [
      for (final axis in _directions) _influence(direction, axis, 5.6),
    ];
    final sum = weights.reduce((a, b) => a + b);
    return [for (final weight in weights) weight / sum];
  }

  void step(double dt, Vector3? contact, Vector3 drag, double blend) {
    var meanRadial = 0.0;
    for (var i = 0; i < _directions.length; i++) {
      meanRadial += _offsets[i].dot(_directions[i]);
    }
    meanRadial /= _directions.length;
    for (var i = 0; i < _directions.length; i++) {
      final axis = _directions[i];
      final offset = _offsets[i];
      final nearby = Vector3.zero();
      for (final neighbor in _neighbors[i]) {
        nearby.add(_offsets[neighbor]);
      }
      nearby.scale(1 / _neighbors[i].length);
      final force = _forces[i]
        ..setFrom(offset * -117 - _velocities[i] * 10.5)
        ..add((nearby - offset) * 38)
        ..add(axis * (-meanRadial * 160));

      if (contact != null) {
        final pressure = _influence(contact, axis, 4.8) * (1 - blend);
        final traction = _influence(contact, axis, 1.85) * blend;
        force
          ..add((axis * (-0.52 * pressure) - offset) * (990 * pressure))
          ..add((drag * traction - offset) * (1850 * traction));
      }
    }
    for (var i = 0; i < _directions.length; i++) {
      _velocities[i].add(_forces[i] * (dt / 1.65));
      _offsets[i].add(_velocities[i] * dt);
    }
  }

  void _fillPositions() {
    for (var i = 0; i < _rest.length; i++) {
      final p = _rest[i];
      var x = p.x, y = p.y, z = p.z;
      for (var j = 0; j < _offsets.length; j++) {
        final offset = _offsets[j];
        final w = _weights[i][j];
        x += offset.x * w;
        y += offset.y * w;
        z += offset.z * w;
      }
      _positions[i * 3] = x;
      _positions[i * 3 + 1] = y;
      _positions[i * 3 + 2] = z;
    }
  }

  bool settle() {
    for (var i = 0; i < _offsets.length; i++) {
      if (_offsets[i].length2 > 1e-6 || _velocities[i].length2 > 1e-4) {
        return false;
      }
    }
    for (var i = 0; i < _offsets.length; i++) {
      _offsets[i].setZero();
      _velocities[i].setZero();
    }
    return true;
  }

  void write() {
    _fillPositions();
    geometry.rebuild(
      positions: Float32List.sublistView(_positions),
      texCoords: _uv,
      colors: _colors,
      indices: _indices,
    );
  }
}
