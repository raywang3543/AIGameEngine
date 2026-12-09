import 'dart:ui' show Canvas, Color, FilterQuality;

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show protected;

import 'atlas_sampling_canvas.dart';

/// A Flame game with optional named worlds.
class EngineGame extends FlameGame {
  EngineGame({
    Map<String, World Function()> scenes = const {},
    String? initialScene,
    this.background = const Color(0xFF101418),
    this.atlasFilterQuality = FilterQuality.low,
  }) : _scenes = Map.unmodifiable(scenes),
       _initialScene = initialScene {
    if (scenes.isNotEmpty &&
        (initialScene == null || !scenes.containsKey(initialScene))) {
      throw ArgumentError(
        'A registered initialScene is required when scenes are supplied',
      );
    }
    if (scenes.isEmpty && initialScene != null) {
      throw ArgumentError('initialScene must refer to a registered scene');
    }
  }

  final Map<String, World Function()> _scenes;
  final String? _initialScene;
  final Color background;

  /// Default sampling for atlas batches and sprites drawn from image regions.
  /// Set to [FilterQuality.none] to retain Flame's nearest-neighbor default.
  final FilterQuality atlasFilterQuality;

  RouterComponent? _router;

  @override
  Color backgroundColor() => background;

  @override
  void renderTree(Canvas canvas) {
    super.renderTree(
      atlasFilterQuality == FilterQuality.none
          ? canvas
          : AtlasSamplingCanvas(canvas, atlasFilterQuality),
    );
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    if (_initialScene != null) {
      _router = RouterComponent(
        initialRoute: _initialScene,
        routes: {
          for (final entry in _scenes.entries)
            entry.key: WorldRoute(entry.value, maintainState: false),
        },
      );
      await add(_router!);
    }
  }

  void switchScene(String id) {
    if (!_scenes.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'Unknown scene');
    }
    final router = _router;
    if (router == null) throw StateError('The engine has not loaded yet');
    onSceneChanging();
    router.pushReplacementNamed(id);
  }

  /// Called before replacing a registered world.
  @protected
  void onSceneChanging() {}

  /// Called by the host with its combined foreground and keyboard focus state.
  void onHostActiveChanged(bool active) {}

  @override
  void onDispose() {
    try {
      dispose();
    } finally {
      super.onDispose();
    }
  }
}
