import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_asset/game_asset.dart';
import 'package:game_audio/src/audio_source_cache.dart';
import 'package:game_audio/src/backend/backend.dart';

final class _Loader extends Fake implements AudioBackend {
  final loads = <Completer<Object>>[];
  @override
  Future<Object> load(AssetRef asset) {
    final load = Completer<Object>();
    loads.add(load);
    return load.future;
  }
}

final class _Buffer implements ReleasableAudioBuffer {
  int releases = 0;
  @override
  void release() => releases++;
}

void main() {
  final asset = AssetRef(AssetCategory.audio, 'music/melody.mp3');
  test(
    'clear during loading releases the eventual buffer exactly once',
    () async {
      final backend = _Loader();
      final cache = SourceCache(backend);
      final entry = cache.acquire(asset);
      cache.release(entry);
      cache.clear();
      final buffer = _Buffer();
      backend.loads.single.complete(buffer);
      await entry.buffer;
      cache.clear();
      expect(buffer.releases, 1);
    },
  );

  test('a failed lease cannot evict the replacement after a retry', () async {
    final backend = _Loader();
    final cache = SourceCache(backend);
    final failed = cache.acquire(asset);
    backend.loads.single.completeError(StateError('decode failed'));
    await expectLater(failed.buffer, throwsStateError);
    final replacement = cache.acquire(asset);
    cache.unload(asset.bundleKey);
    cache.release(failed);
    final shared = cache.acquire(asset);
    expect(shared, same(replacement));
    final buffer = _Buffer();
    backend.loads.last.complete(buffer);
    await shared.buffer;
    cache.clear();
    cache.release(shared);
    expect(buffer.releases, 0);
    cache.release(replacement);
    expect(buffer.releases, 1);
    expect(backend.loads, hasLength(2));
  });
}
