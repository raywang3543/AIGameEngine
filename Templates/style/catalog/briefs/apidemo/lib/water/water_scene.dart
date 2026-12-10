import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import 'splash.dart';

class WaterScene {
  WaterScene._(
    this.scene,
    this._water,
    this._sky,
    this._mountain,
    this._stars,
    this._splash,
  );

  final Scene scene;
  final PreprocessedMaterial _water;
  final PreprocessedSky _sky;
  final UnlitMaterial _mountain;
  final List<Node> _stars;
  final Splash _splash;

  final camera = PerspectiveCamera(
    position: Vector3(0, 3.6, -14),
    target: Vector3(0, 2.0, 2),
    fovRadiansY: 45 * degrees2Radians,
  );

  static Future<WaterScene> load() async {
    await Scene.initializeStaticResources();
    const materials = 'lib/water/materials';
    final water = await loadFmatMaterial('$materials/water.fmat');
    final sky = await loadFmatSky('$materials/twilight.fmat');
    final spray = await loadFmatMaterial('$materials/splash.fmat');

    final scene = Scene()
      ..skybox = Skybox(sky)
      ..environmentIntensity = 0.14;
    scene.postProcess.bloom
      ..enabled = true
      ..threshold = 0.85
      ..intensity = 0.35;

    final lake = Node(
      name: 'Lake',
      mesh: Mesh(PlaneGeometry(width: 400, depth: 400), water),
    )..addComponent(PlanarReflectorComponent(resolutionScale: 0.5));
    final mountainMaterial = UnlitMaterial();
    final mountain = Node(
      name: 'Mountain',
      mesh: Mesh(_mountainGeometry(), mountainMaterial),
    );

    final starGeometry = _starGeometry();
    final starMaterial = UnlitMaterial();
    final stars = List.generate(
      3,
      (index) => Node(
        name: 'Star ${index + 1}',
        mesh: Mesh(starGeometry, starMaterial),
      )..visible = false,
    );
    final splash = Splash(spray, maxImpacts: stars.length);
    scene
      ..add(lake)
      ..add(mountain)
      ..add(splash.node);
    for (final star in stars) {
      scene.add(star);
    }

    return WaterScene._(scene, water, sky, mountainMaterial, stars, splash)
      ..setDaylight(false);
  }

  void setDaylight(bool daylight) {
    _sky.parameters.setFloat('daylight', daylight ? 1 : 0);
    _water.parameters
      ..setVec4(
        'deep_color',
        daylight
            ? Vector4(0.018, 0.074, 0.095, 1)
            : Vector4(0.004, 0.011, 0.027, 1),
      )
      ..setFloat('reflectivity', daylight ? 0.92 : 1.1);
    _mountain.baseColorFactor = daylight
        ? Vector4(8.5, 11.0, 4.1, 1)
        : Vector4.all(1);
    scene.postProcess.bloom.intensity = daylight ? 0.22 : 0.35;
  }

  void update(Duration elapsed) {
    final time = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    _water.parameters.setFloat('time', time);
    _splash.begin();
    final viewDirection = (camera.target - camera.position).normalized();

    // Each lane uses the same fall and impact clock with a different phase.
    const fallTime = 1.65;
    const cycle = 4.2;
    const lanes = [(-2.6, 2.1, 0.62), (0.12, 3.2, -0.4), (2.3, 1.4, -0.57)];
    for (var i = 0; i < lanes.length; i++) {
      final (x, z, drift) = lanes[i];
      final age = (time + 0.35 - i * cycle / lanes.length) % cycle;
      final star = _stars[i];
      star.visible = age < fallTime;
      if (star.visible) {
        final progress = age / fallTime;
        final y = 0.05 + 6.2 * (1 - progress * progress);
        star
          ..position = Vector3(x - drift * (1 - progress), y, z)
          ..rotation = Quaternion.euler(age * 1.8 + i, age * 0.4, -age * 1.6);
        _splash.trail(star.position, drift, progress, viewDirection);
      } else {
        _splash.impact(Vector3(x, 0.03, z), age - fallTime, viewDirection);
      }
    }
    _splash.commit();
  }
}

Geometry _starGeometry() {
  final builder = GeometryBuilder(deduplicate: false);
  final outline = List.generate(10, (index) {
    final angle = math.pi / 2 + index * math.pi / 5;
    final radius = index.isEven ? 0.4 : 0.19;
    return Vector3(radius * math.cos(angle), radius * math.sin(angle), 0);
  });

  for (var i = 0; i < outline.length; i++) {
    final a = outline[i];
    final b = outline[(i + 1) % outline.length];
    final gold = Vector4(2.8, i.isEven ? 1.9 : 1.25, 0.42, 1);
    builder.color(gold);
    final first = builder.addVertex(a);
    final second = builder.addVertex(b);
    final front = builder.addVertex(Vector3(0, 0, 0.105));
    final back = builder.addVertex(Vector3(0, 0, -0.105));
    builder
      ..addTriangle(first, second, front)
      ..addTriangle(second, first, back);
  }
  return builder.build();
}

Geometry _mountainGeometry() {
  const silhouette = [
    (-13.0, 0.1, 31.0),
    (-9.0, 1.3, 31.8),
    (-6.4, 2.0, 31.0),
    (-3.8, 4.25, 33.1),
    (-2.05, 3.65, 32.6),
    (-0.5, 5.25, 33.5),
    (1.3, 3.75, 32.0),
    (3.8, 2.55, 31.8),
    (6.5, 2.0, 31.0),
    (9.0, 0.85, 31.5),
    (12.8, 0.05, 32.0),
  ];
  final rows = [
    [for (final (x, _, z) in silhouette) Vector3(x * 1.18, -0.28, z - 9)],
    [
      for (final (x, y, z) in silhouette)
        Vector3(x * 1.06 + 0.7, y * 0.38 - 0.13, z - 4.5),
    ],
    [for (final (x, y, z) in silhouette) Vector3(x, y, z)],
    [for (final (x, _, z) in silhouette) Vector3(x * 1.08, -0.28, z + 5)],
  ];
  final builder = GeometryBuilder(deduplicate: false);
  final light = Vector3(-0.75, 0.4, -0.2).normalized();

  void face(Vector3 a, Vector3 b, Vector3 c) {
    final normal = (b - a).cross(c - a).normalized();
    final moonlight = math.max(0.0, normal.dot(light));
    final altitude = ((a.y + b.y + c.y) / 9).clamp(0.0, 1.0);
    final tone = 0.2 + altitude * (0.33 + moonlight * 0.8);
    builder.color(Vector4(0.032 * tone, 0.041 * tone, 0.09 * tone, 1));
    builder.addTriangle(
      builder.addVertex(a),
      builder.addVertex(b),
      builder.addVertex(c),
    );
  }

  for (var row = 0; row < rows.length - 1; row++) {
    final near = rows[row];
    final far = rows[row + 1];
    for (var i = 0; i < silhouette.length - 1; i++) {
      face(near[i], far[i], near[i + 1]);
      face(near[i + 1], far[i], far[i + 1]);
    }
  }
  return builder.build();
}
