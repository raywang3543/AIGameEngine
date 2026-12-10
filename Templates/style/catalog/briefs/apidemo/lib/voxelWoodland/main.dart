import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart'
    show PerspectiveCamera, RenderView, SceneView;
import 'package:vector_math/vector_math.dart' show Vector3, degrees2Radians;

import 'valley.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const MaterialApp(debugShowCheckedModeBanner: false, home: _WoodlandView()),
  );
}

class _WoodlandView extends StatefulWidget {
  const _WoodlandView();

  @override
  State<_WoodlandView> createState() => _WoodlandViewState();
}

class _WoodlandViewState extends State<_WoodlandView> {
  final _focus = FocusNode();
  final _keys = <PhysicalKeyboardKey>{};
  final _camera = PerspectiveCamera(
    fovRadiansY: 53 * degrees2Radians,
    fovNear: 0.08,
    fovFar: 220,
  );
  late final Future<WoodlandValley> _load;
  WoodlandValley? _valley;
  double _x = 0;
  double _z = 5.5;
  double _eyeY = 0;
  double _yaw = 0.29;
  double _pitch = -0.10;

  static final _movementKeys = {
    PhysicalKeyboardKey.keyW,
    PhysicalKeyboardKey.keyS,
    PhysicalKeyboardKey.keyA,
    PhysicalKeyboardKey.keyD,
    PhysicalKeyboardKey.arrowLeft,
    PhysicalKeyboardKey.arrowRight,
    PhysicalKeyboardKey.arrowUp,
    PhysicalKeyboardKey.arrowDown,
  };

  @override
  void initState() {
    super.initState();
    _load = _loadScene();
  }

  Future<WoodlandValley> _loadScene() async {
    final valley = await WoodlandValley.load();
    if (!mounted) {
      valley.scene.dispose();
      return valley;
    }
    _x = valley.terrain.trailX(_z) - 0.5;
    _eyeY = valley.terrain.heightAt(_x, _z) + 1.72;
    _placeCamera();
    try {
      await valley.scene.warmUp([RenderView(camera: _camera)]);
    } catch (_) {
      valley.scene.dispose();
      rethrow;
    }
    if (mounted) {
      _valley = valley;
    } else {
      valley.scene.dispose();
    }
    return valley;
  }

  @override
  void dispose() {
    _focus.dispose();
    _valley?.scene.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.physicalKey;
    if (!_movementKeys.contains(key)) return KeyEventResult.ignored;
    if (event is KeyUpEvent) {
      _keys.remove(key);
    } else {
      _keys.add(key);
    }
    return KeyEventResult.handled;
  }

  int _axis(PhysicalKeyboardKey positive, PhysicalKeyboardKey negative) =>
      (_keys.contains(positive) ? 1 : 0) - (_keys.contains(negative) ? 1 : 0);

  void _tick(Duration elapsed, double delta) {
    final valley = _valley!;
    final dt = delta.clamp(0.0, 0.05);
    final forward = _axis(PhysicalKeyboardKey.keyW, PhysicalKeyboardKey.keyS);
    final right = _axis(PhysicalKeyboardKey.keyD, PhysicalKeyboardKey.keyA);
    _yaw +=
        _axis(PhysicalKeyboardKey.arrowRight, PhysicalKeyboardKey.arrowLeft) *
        1.55 *
        dt;
    _pitch =
        (_pitch +
                _axis(
                      PhysicalKeyboardKey.arrowUp,
                      PhysicalKeyboardKey.arrowDown,
                    ) *
                    1.15 *
                    dt)
            .clamp(-0.67, 0.67);

    if (forward != 0 || right != 0) {
      final pace = 4.1 * dt / math.sqrt(forward * forward + right * right);
      final dx = (math.sin(_yaw) * forward + math.cos(_yaw) * right) * pace;
      final dz = (-math.cos(_yaw) * forward + math.sin(_yaw) * right) * pace;
      // Resolve each axis independently so the camera can slide along a trunk
      // or a steep face without snagging on every diagonal step.
      if (valley.canStep(_x, _z, _x + dx, _z)) _x += dx;
      if (valley.canStep(_x, _z, _x, _z + dz)) _z += dz;
    }
    final desiredEye = valley.terrain.heightAt(_x, _z) + 1.72;
    _eyeY += (desiredEye - _eyeY) * (1 - math.exp(-dt * 15));
    _placeCamera();
    valley.update(elapsed);
  }

  void _placeCamera() {
    final level = math.cos(_pitch);
    final eye = Vector3(_x, _eyeY, _z);
    _camera
      ..position = eye
      ..target =
          eye +
          Vector3(
            math.sin(_yaw) * level,
            math.sin(_pitch),
            -math.cos(_yaw) * level,
          );
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFB7C9C4),
    child: FutureBuilder<WoodlandValley>(
      future: _load,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(
              '场景加载失败\n${snapshot.error}',
              textAlign: TextAlign.center,
            ),
          );
        }
        final valley = snapshot.data;
        if (valley == null) return const SizedBox.expand();
        return Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _onKey,
          onFocusChange: (focused) {
            if (!focused) _keys.clear();
          },
          child: SceneView(valley.scene, camera: _camera, onTick: _tick),
        );
      },
    ),
  );
}
