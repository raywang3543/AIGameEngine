import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'asset_paths.dart';

/// A load failure with the resource key and original cause.
final class AssetLoadException implements Exception {
  const AssetLoadException(this.key, this.cause);

  final String key;
  final Object cause;

  @override
  String toString() => 'Unable to load asset "$key": $cause';
}

/// Reads assets without taking ownership of decoded images or audio players.
final class GameAssets {
  GameAssets({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;

  Future<ByteData> loadBytes(AssetRef ref) async {
    try {
      return await _bundle.load(ref.bundleKey);
    } catch (error, stack) {
      Error.throwWithStackTrace(
        AssetLoadException(ref.bundleKey, error),
        stack,
      );
    }
  }

  Future<String> loadText(AssetRef ref) async {
    try {
      return await _bundle.loadString(ref.bundleKey, cache: false);
    } catch (error, stack) {
      Error.throwWithStackTrace(
        AssetLoadException(ref.bundleKey, error),
        stack,
      );
    }
  }

  AssetImage imageProvider(AssetRef ref) {
    if (!ref.category.isImage) {
      throw ArgumentError.value(ref.bundleKey, 'ref', 'Expected an image');
    }
    return AssetImage(
      ref.packagePath,
      package: AssetRef.packageName,
      bundle: _bundle,
    );
  }
}
