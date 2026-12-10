import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart' show RenderView, SceneView;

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
  final _keys = <PhysicalKeyboardKey>{};
  late final Future<WoodlandValley> _load;
  WoodlandValley? _valley;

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
      valley.dispose();
      return valley;
    }
    try {
      await valley.scene.warmUp([RenderView(camera: valley.walker.camera)]);
    } catch (_) {
      valley.dispose();
      rethrow;
    }
    if (mounted) {
      _valley = valley;
    } else {
      valley.dispose();
    }
    return valley;
  }

  @override
  void dispose() {
    _valley?.dispose();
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

  void _tick(Duration elapsed, double dt) {
    _valley!.tick(
      dt.clamp(0.0, 0.05),
      forward: _axis(PhysicalKeyboardKey.keyW, PhysicalKeyboardKey.keyS),
      strafe: _axis(PhysicalKeyboardKey.keyD, PhysicalKeyboardKey.keyA),
      yaw: _axis(PhysicalKeyboardKey.arrowRight, PhysicalKeyboardKey.arrowLeft),
      pitch: _axis(PhysicalKeyboardKey.arrowUp, PhysicalKeyboardKey.arrowDown),
    );
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF8FB7E0),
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
          autofocus: true,
          onKeyEvent: _onKey,
          onFocusChange: (focused) {
            if (!focused) _keys.clear();
          },
          child: SceneView(
            valley.scene,
            camera: valley.walker.camera,
            onTick: _tick,
          ),
        );
      },
    ),
  );
}
