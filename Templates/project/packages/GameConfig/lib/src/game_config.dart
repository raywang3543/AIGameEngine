import 'dart:convert';

import 'package:flutter/services.dart';

typedef ConfigJsonLoader = Future<Object?> Function(String name);
typedef ConfigFileLister = Future<List<String>> Function();

/// Loads hand-authored JSON assets as one immutable configuration snapshot.
class GameConfig {
  GameConfig({
    ConfigJsonLoader? loader,
    ConfigFileLister? files,
    AssetBundle? bundle,
  }) : _loader = loader ?? ((name) => _loadAsset(bundle ?? rootBundle, name)),
       _files = files ?? (() => _listAssets(bundle ?? rootBundle));

  static const _prefix = 'packages/game_config/assets/configs/';
  static final _validName = RegExp(r'^[a-zA-Z0-9_-]+(?:/[a-zA-Z0-9_-]+)*$');
  final ConfigJsonLoader _loader;
  final ConfigFileLister _files;
  Map<String, Object?>? _data;
  Future<void>? _pending;

  bool get isLoaded => _data != null;
  Map<String, Object?> get data =>
      _data ?? (throw StateError('Configuration has not loaded'));

  /// Names are relative JSON paths without the .json extension.
  Object? operator [](String name) {
    if (!data.containsKey(name)) {
      throw StateError('Missing configuration: $name');
    }
    return data[name];
  }

  Map<String, Object?> object(String name) {
    final value = this[name];
    if (value is! Map<String, Object?>) {
      throw FormatException('Configuration $name must be an object');
    }
    return value;
  }

  List<Map<String, Object?>> records(String name) {
    final value = this[name];
    if (value is! List<Object?> ||
        value.any((item) => item is! Map<String, Object?>)) {
      throw FormatException('Configuration $name must be an array of objects');
    }
    return List.unmodifiable(value.cast<Map<String, Object?>>());
  }

  static Future<List<String>> _listAssets(AssetBundle bundle) async {
    final manifest = await AssetManifest.loadFromAssetBundle(bundle);
    return manifest
        .listAssets()
        .where((path) => path.startsWith(_prefix) && path.endsWith('.json'))
        .map((path) => path.substring(_prefix.length, path.length - 5))
        .toList();
  }

  static Future<Object?> _loadAsset(AssetBundle bundle, String name) async =>
      jsonDecode(await bundle.loadString('$_prefix$name.json', cache: false));

  static Object? _freeze(Object? value) {
    if (value is Map<String, Object?>) {
      return Map<String, Object?>.unmodifiable(
        value.map((key, child) => MapEntry(key, _freeze(child))),
      );
    }
    if (value is List<Object?>) {
      return List<Object?>.unmodifiable(value.map(_freeze));
    }
    if (value == null ||
        value is String ||
        value is bool ||
        (value is num && value.isFinite)) {
      return value;
    }
    throw const FormatException('Configuration contains a non-JSON value');
  }

  Future<void> load() => isLoaded ? Future<void>.value() : reload();

  /// Reloads bundled JSON, coalescing concurrent calls. Failure retains old data.
  /// This does not fetch changed source files or deploy new assets to browsers.
  Future<void> reload() =>
      _pending ??= _load().whenComplete(() => _pending = null);

  Future<void> _load() async {
    final names = List<String>.of(await _files())..sort();
    final seen = <String>{};
    for (final name in names) {
      if (!_validName.hasMatch(name) || !seen.add(name.toLowerCase())) {
        throw FormatException('Invalid or duplicate configuration name: $name');
      }
    }
    final values = await Future.wait(names.map(_loader));
    final candidate = <String, Object?>{};
    for (var index = 0; index < names.length; index++) {
      final value = values[index];
      if (value is! Map<String, Object?> && value is! List<Object?>) {
        throw FormatException(
          'Configuration ${names[index]} root must be an object or array',
        );
      }
      candidate[names[index]] = _freeze(value);
    }
    _data = Map.unmodifiable(candidate);
  }
}
