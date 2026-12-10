import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import 'exhaust.dart';
import 'fireworks.dart';
import 'particles.dart';

class NightScene {
  NightScene._(
    this.scene,
    this._night,
    this._smokeMaterial,
    this._light,
    this._smoke,
  );

  final Scene scene;
  final PreprocessedMaterial _night, _smokeMaterial;
  final ParticleBatch _light, _smoke;
  final _fireworks = Fireworks();
  final _exhaust = Exhaust();
  final camera = OrthographicCamera(
    position: Vector3(0, 0, 18),
    projection: OrthographicProjection(size: OrthographicSize.contain(16, 12)),
  );
  double _clock = 0;

  static Future<NightScene> load() async {
    await Scene.initializeStaticResources();
    const path = 'lib/moonlightSalvo';
    final [night, light, smoke] = await Future.wait([
      loadFmatMaterial('$path/night.fmat'),
      loadFmatMaterial('$path/light.fmat'),
      loadFmatMaterial('$path/smoke.fmat'),
    ]);
    final backdrop = MeshGeometry.fromArrays(
      positions: Float32List.fromList([
        -8.1,
        -6.1,
        -4,
        8.1,
        -6.1,
        -4,
        -8.1,
        6.1,
        -4,
        8.1,
        6.1,
        -4,
      ]),
      indices: const [0, 1, 2, 2, 1, 3],
    );
    final lightBatch = ParticleBatch(light, capacity: 26000);
    final smokeBatch = ParticleBatch(smoke, capacity: 2200);
    final scene = Scene()
      ..add(Node(name: 'Night sky', mesh: Mesh(backdrop, night)))
      ..add(smokeBatch.node)
      ..add(lightBatch.node);
    scene.postProcess.bloom
      ..enabled = true
      ..threshold = 0.73
      ..intensity = 0.39
      ..scatter = 0.70;
    final demo = NightScene._(scene, night, smoke, lightBatch, smokeBatch);
    try {
      demo._draw();
      await scene.warmUp([RenderView(camera: demo.camera)]);
      return demo;
    } catch (_) {
      scene.dispose();
      rethrow;
    }
  }

  void advance(double dt) {
    if (dt <= 0) return;
    _clock = (_clock + dt) % Fireworks.period;
    _draw();
  }

  void _draw() {
    _light.begin();
    _smoke.begin();
    final flash = _fireworks.draw(_clock, _light, _smoke);
    _exhaust.draw(_clock, _light, _smoke);
    final phase = _clock / Fireworks.period * math.pi * 2;
    _night.parameters
      ..setFloat('phase', phase)
      ..setVec4('flash', Vector4(flash.x, flash.y, flash.z, 0));
    _smokeMaterial.parameters.setFloat('phase', phase);
    _smoke.commit();
    _light.commit();
  }
}
