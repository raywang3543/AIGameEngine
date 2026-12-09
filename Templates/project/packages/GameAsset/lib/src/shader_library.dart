import 'dart:ui' as ui;

import 'asset_paths.dart';
import 'resource_scope.dart';

typedef ProgramLoader = Future<ui.FragmentProgram> Function(String asset);

/// Programs are cached; every shader instance has its own uniforms and owner.
class ShaderLibrary {
  ShaderLibrary({ProgramLoader? loader})
    : _loader = loader ?? ui.FragmentProgram.fromAsset;
  final ProgramLoader _loader;
  final Map<String, Future<ui.FragmentProgram>> _programs = {};

  int get cachedProgramCount => _programs.length;

  Future<ui.FragmentProgram> loadAsset(AssetRef ref) => load(_assetKey(ref));

  Future<ui.FragmentShader> createAsset(AssetRef ref, ResourceScope owner) =>
      create(_assetKey(ref), owner);

  String _assetKey(AssetRef ref) {
    if (ref.category != AssetCategory.shader2d) {
      throw ArgumentError.value(ref.bundleKey, 'ref', 'Expected a 2D shader');
    }
    return ref.bundleKey;
  }

  Future<ui.FragmentProgram> load(String asset) {
    return _programs.putIfAbsent(asset, () {
      late final Future<ui.FragmentProgram> pending;
      pending = Future.sync(() => _loader(asset)).then(
        (program) => program,
        onError: (Object error, StackTrace stack) {
          if (identical(_programs[asset], pending)) _programs.remove(asset);
          Error.throwWithStackTrace(error, stack);
        },
      );
      return pending;
    });
  }

  Future<ui.FragmentShader> create(String asset, ResourceScope owner) async {
    final pending = load(asset);
    final program = await pending;
    if (owner.isDisposed || !identical(_programs[asset], pending)) {
      throw StateError('Shader owner has been disposed: $asset');
    }
    return owner.own<ui.FragmentShader>(
      program.fragmentShader(),
      (shader) => shader.dispose(),
    );
  }

  void clear() => _programs.clear();
}
