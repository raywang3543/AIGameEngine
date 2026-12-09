import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'asset_paths.dart';
import 'game_assets.dart';

/// Owns decoded package images. Callers borrow images until the cache clears.
final class GameImageCache {
  GameImageCache({AssetBundle? bundle}) : _assets = GameAssets(bundle: bundle);

  final GameAssets _assets;
  final _images = <String, ui.Image>{};
  final _pending = <String, Future<ui.Image>>{};
  int _generation = 0;
  bool _disposed = false;

  int get length => _images.length;

  Future<ui.Image> load(AssetRef ref) {
    final key = ref.bundleKey;
    if (_disposed) {
      return Future.error(StateError('Image cache disposed: $key'));
    }
    if (!ref.category.isImage) {
      throw ArgumentError.value(key, 'ref', 'Expected an image');
    }
    if (_images[key] case final image?) return Future.value(image);
    return _pending.putIfAbsent(key, () => _decode(ref, key, _generation));
  }

  Future<ui.Image> _decode(AssetRef ref, String key, int generation) async {
    try {
      final data = await _assets.loadBytes(ref);
      final codec = await ui.instantiateImageCodec(Uint8List.sublistView(data));
      try {
        final image = (await codec.getNextFrame()).image;
        if (generation != _generation) {
          image.dispose();
          throw StateError('Image cache cleared while loading');
        }
        _images[key] = image;
        return image;
      } finally {
        codec.dispose();
      }
    } on AssetLoadException {
      rethrow;
    } catch (error, stack) {
      Error.throwWithStackTrace(AssetLoadException(key, error), stack);
    } finally {
      if (generation == _generation) _pending.remove(key);
    }
  }

  void clear() {
    _generation++;
    _pending.clear();
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    clear();
  }
}
