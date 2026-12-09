import 'dart:async';

import 'package:flutter/material.dart' show TextButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_scene/scene.dart';

/// Owns a scene, bounds simulation deltas and pauses rendering in background.
/// The host calls [createScene] once for each [sceneKey] or retry.
class SceneHost extends StatefulWidget {
  const SceneHost({
    super.key,
    required this.createScene,
    this.prepareScene,
    this.releaseScene,
    this.sceneKey,
    this.camera,
    this.onTick,
    this.running = true,
    this.loadingBuilder,
    this.errorBuilder,
    this.viewBuilder,
  });

  final Scene Function() createScene;

  /// Loads dependencies after GPU initialization and before revealing the view.
  final FutureOr<void> Function(Scene scene)? prepareScene;

  /// Releases application resources after nodes detach and before scene disposal.
  /// Each scene keeps the callback supplied when that scene was created.
  final void Function(Scene scene)? releaseScene;

  /// Change this value to replace the current scene or retry a failed load.
  final Object? sceneKey;
  final Camera? camera;
  final SceneTickCallback? onTick;
  final bool running;
  final WidgetBuilder? loadingBuilder;
  final Widget Function(BuildContext, Object)? errorBuilder;

  /// Wraps the active SceneView while preserving the host's loading and retry UI.
  final Widget Function(BuildContext context, Widget view)? viewBuilder;

  @override
  State<SceneHost> createState() => _SceneHostState();
}

class _SceneHostState extends State<SceneHost> with WidgetsBindingObserver {
  Scene? _scene;
  void Function(Scene scene)? _releaseSceneResources;
  int _generation = 0;
  Object? _error;
  bool _ready = false;
  bool _foreground = true;

  void _onSceneTick(Duration elapsed, double delta) {
    widget.onTick?.call(elapsed, delta.clamp(0.0, 1 / 20));
  }

  @override
  void didUpdateWidget(SceneHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sceneKey != widget.sceneKey) {
      _replaceScene();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _initialize();
  }

  Future<void> _initialize() async {
    final generation = ++_generation;
    try {
      await Scene.initializeStaticResources();
      if (!mounted || generation != _generation) return;
      final scene = _scene = widget.createScene();
      _releaseSceneResources = widget.releaseScene;
      if (widget.prepareScene case final prepare?) {
        await prepare(scene);
      }
      if (!mounted || generation != _generation) return;
      setState(() => _ready = true);
    } catch (error) {
      if (!mounted || generation != _generation) return;
      try {
        _releaseScene();
      } finally {
        setState(() => _error = error);
      }
    }
  }

  void _replaceScene() {
    _releaseScene(afterViewUnmounts: _ready);
    _ready = false;
    _error = null;
    _initialize();
  }

  void _releaseScene({bool afterViewUnmounts = false}) {
    final scene = _scene;
    final releaseResources = _releaseSceneResources;
    _scene = null;
    _releaseSceneResources = null;
    if (scene == null) return;

    void release() {
      try {
        scene.root.removeAll();
      } finally {
        try {
          releaseResources?.call(scene);
        } finally {
          scene.dispose();
        }
      }
    }

    if (afterViewUnmounts) {
      WidgetsBinding.instance.addPostFrameCallback((_) => release());
    } else {
      release();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setState(() => _foreground = state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _generation++;
    try {
      _releaseScene();
    } finally {
      super.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error case final error?) {
      return widget.errorBuilder?.call(context, error) ??
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('3D scene load failed: $error'),
                TextButton(
                  onPressed: () => setState(_replaceScene),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
    }
    if (!_ready) {
      return widget.loadingBuilder?.call(context) ?? const SizedBox.expand();
    }
    // flutter_scene 0.24.3 recreates a SingleTickerProvider ticker when
    // autoTick is toggled twice. Keep the ticker and mute it via TickerMode.
    final view = TickerMode(
      enabled: _foreground && widget.running,
      child: SceneView(
        _scene!,
        camera: widget.camera,
        warmUp: true,
        loadingBuilder: (context, _) =>
            widget.loadingBuilder?.call(context) ?? const SizedBox.expand(),
        autoTick: true,
        maxFrameRate: 60,
        onTick: _onSceneTick,
      ),
    );
    return widget.viewBuilder?.call(context, view) ?? view;
  }
}
