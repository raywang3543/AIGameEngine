import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart' show PerspectiveCamera, SceneView;
import 'package:vector_math/vector_math.dart' show Vector3, degrees2Radians;

import 'street.dart';

void main() => runApp(
  const MaterialApp(
    title: '花だより通り',
    debugShowCheckedModeBanner: false,
    home: StreetDemo(),
  ),
);

class StreetDemo extends StatefulWidget {
  const StreetDemo({super.key});

  @override
  State<StreetDemo> createState() => _StreetDemoState();
}

class _StreetDemoState extends State<StreetDemo> {
  final _focus = FocusNode();
  final _keys = <LogicalKeyboardKey>{};
  final _camera = PerspectiveCamera(
    fovRadiansY: 53 * degrees2Radians,
    fovNear: 0.25,
    fovFar: 600,
  );
  late final Future<ShoppingStreet> _loading;
  ShoppingStreet? _street;
  static const _startingPitch = 0.175;
  double _x = 0.34, _z = -2.5, _yaw = -0.023, _pitch = _startingPitch;

  static const _forward = [LogicalKeyboardKey.keyW, LogicalKeyboardKey.arrowUp];
  static const _back = [LogicalKeyboardKey.keyS, LogicalKeyboardKey.arrowDown];
  static const _left = [LogicalKeyboardKey.keyA, LogicalKeyboardKey.arrowLeft];
  static const _right = [
    LogicalKeyboardKey.keyD,
    LogicalKeyboardKey.arrowRight,
  ];

  @override
  void initState() {
    super.initState();
    _placeCamera();
    _loading = _load();
  }

  Future<ShoppingStreet> _load() async {
    final street = await ShoppingStreet.load();
    if (mounted) {
      _street = street;
    } else {
      street.scene.dispose();
    }
    return street;
  }

  @override
  void dispose() {
    _focus.dispose();
    _street?.scene.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final post = _street?.post;
    if (post != null && event is KeyDownEvent) {
      if (key == LogicalKeyboardKey.keyO) {
        post.setInkEnabled(!post.inkEnabled);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyG) {
        post.setGradeEnabled(!post.gradeEnabled);
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.keyR && event is KeyDownEvent) {
      _reset();
      return KeyEventResult.handled;
    }
    const movement = [..._forward, ..._back, ..._left, ..._right];
    if (!movement.contains(key)) return KeyEventResult.ignored;
    if (event is KeyUpEvent) {
      _keys.remove(key);
    } else {
      _keys.add(key);
    }
    return KeyEventResult.handled;
  }

  void _reset() {
    _x = 0.34;
    _z = -2.5;
    _yaw = -0.023;
    _pitch = _startingPitch;
    _placeCamera();
    _focus.requestFocus();
  }

  void _walk(double forward, double sideways) {
    final dx = math.sin(_yaw) * forward + math.cos(_yaw) * sideways;
    final dz = math.cos(_yaw) * forward - math.sin(_yaw) * sideways;
    _x = (_x + dx).clamp(-2.23, 2.23);
    _z = (_z + dz).clamp(-4.3, 25.0);
    _placeCamera();
  }

  void _placeCamera() {
    final eye = Vector3(_x, 1.68, _z);
    final level = math.cos(_pitch);
    _camera
      ..position = eye
      ..target =
          eye +
          Vector3(
            math.sin(_yaw) * level,
            math.sin(_pitch),
            math.cos(_yaw) * level,
          );
  }

  void _tick(ShoppingStreet street, Duration elapsed, double dt) {
    int pressed(List<LogicalKeyboardKey> pair) =>
        pair.any(_keys.contains) ? 1 : 0;
    final forward = pressed(_forward) - pressed(_back);
    final sideways = pressed(_right) - pressed(_left);
    if (forward != 0 || sideways != 0) {
      final pace =
          3.1 *
          dt.clamp(0.0, 0.05) /
          math.sqrt(forward * forward + sideways * sideways);
      _walk(forward * pace, sideways * pace);
    }
    street.update(elapsed);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFAFCFD3),
      body: FutureBuilder<ShoppingStreet>(
        future: _loading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  '街区加载失败\n${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final street = snapshot.data;
          if (street == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return Focus(
            autofocus: true,
            focusNode: _focus,
            onKeyEvent: _onKey,
            onFocusChange: (focused) {
              if (!focused) _keys.clear();
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                Listener(
                  onPointerSignal: (event) {
                    if (event is PointerScrollEvent) {
                      _walk(
                        (-event.scrollDelta.dy * 0.009).clamp(-0.8, 0.8),
                        0,
                      );
                    }
                  },
                  child: GestureDetector(
                    onPanStart: (_) => _focus.requestFocus(),
                    onPanUpdate: (details) {
                      _yaw += details.delta.dx * 0.0042;
                      _pitch = (_pitch - details.delta.dy * 0.0042).clamp(
                        -0.58,
                        0.75,
                      );
                      _placeCamera();
                    },
                    child: SceneView(
                      street.scene,
                      camera: _camera,
                      onTick: (elapsed, dt) => _tick(street, elapsed, dt),
                    ),
                  ),
                ),
                SafeArea(
                  minimum: const EdgeInsets.all(14),
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: Material(
                      color: const Color(0xE6293C3E),
                      borderRadius: BorderRadius.circular(22),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: () {
                              _walk(0.9, 0);
                              _focus.requestFocus();
                            },
                            icon: const Icon(
                              Icons.keyboard_arrow_up_rounded,
                              color: Colors.white,
                            ),
                            tooltip: '前进',
                          ),
                          IconButton(
                            onPressed: () {
                              _walk(-0.9, 0);
                              _focus.requestFocus();
                            },
                            icon: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: Colors.white,
                            ),
                            tooltip: '后退',
                          ),
                          IconButton(
                            onPressed: _reset,
                            icon: const Icon(
                              Icons.replay_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                            tooltip: '返回起点',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
