import 'package:game_asset/game_asset.dart';

import 'backend/backend.dart';

/// Both loading requests and playing voices hold a lease on the same buffer.
final class SourceCache {
  SourceCache(this.backend);
  final AudioBackend backend;
  final _entries = <String, SourceEntry>{};
  SourceEntry acquire(AssetRef asset) {
    final key = asset.bundleKey;
    final entry = _entries.putIfAbsent(key, () {
      final entry = SourceEntry(key);
      entry.buffer = Future.sync(() => backend.load(asset))
          .then((value) {
            entry.resource = value;
            _collect(entry);
            return value;
          })
          .catchError((Object error, StackTrace stack) {
            if (identical(_entries[key], entry)) _entries.remove(key);
            Error.throwWithStackTrace(error, stack);
          });
      return entry;
    });
    entry.users++;
    entry.unload = false;
    return entry;
  }

  void release(SourceEntry entry) {
    entry.users--;
    _collect(entry);
  }

  void unload(String key) {
    final entry = _entries[key];
    if (entry == null) return;
    entry.unload = true;
    _collect(entry);
  }

  void _collect(SourceEntry entry) {
    if (entry.unload &&
        entry.users == 0 &&
        entry.resource != null &&
        identical(_entries[entry.key], entry)) {
      _entries.remove(entry.key);
      if (entry.resource case final ReleasableAudioBuffer resource) {
        resource.release();
      }
    }
  }

  void clear() {
    for (final key in _entries.keys.toList()) {
      unload(key);
    }
  }
}

final class SourceEntry {
  SourceEntry(this.key);
  final String key;
  late final Future<Object> buffer;
  Object? resource;
  int users = 0;
  bool unload = false;
}
