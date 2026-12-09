import 'dart:collection';

/// Owns resources that require explicit cleanup.
class ResourceScope {
  final Map<Object, void Function()> _releases = LinkedHashMap.identity();
  bool _disposed = false;
  bool get isDisposed => _disposed;

  T own<T extends Object>(T value, void Function(T) release) {
    if (_disposed) {
      release(value);
      throw StateError('Resource owner has already been disposed');
    }
    _releases.putIfAbsent(
      value,
      () =>
          () => release(value),
    );
    return value;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    Object? failure;
    StackTrace? trace;
    for (final release in _releases.values.toList().reversed) {
      try {
        release();
      } catch (error, stack) {
        failure ??= error;
        trace ??= stack;
      }
    }
    _releases.clear();
    if (failure != null) Error.throwWithStackTrace(failure, trace!);
  }
}
