import 'dart:async';

import 'package:flutter/foundation.dart' show FlutterError, FlutterErrorDetails;
import 'package:flutter/services.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:game_asset/game_asset.dart';

import 'backend.dart';

AudioBackend createBackend() => _SoLoudAudio();

// SoLoud's device is process-wide. Sessions share initialization and only tear
// down a device opened by GameAudio, after the final session has released it.
final class _Device {
  static final engine = SoLoud.instance;
  static Future<void>? opening;
  static int users = 0;
  static bool owned = false;

  static Future<void> acquire() async {
    users++;
    try {
      if (opening != null) {
        await opening;
      } else if (!engine.isInitialized) {
        opening = engine.init();
        try {
          await opening;
          owned = true;
        } finally {
          opening = null;
        }
      }
    } catch (_) {
      users--;
      rethrow;
    }
  }

  static void release() {
    if (--users == 0 && owned) {
      owned = false;
      if (engine.isInitialized) engine.deinit();
    }
  }
}

final class _SoLoudAudio implements AudioBackend {
  final engine = _Device.engine;
  final _buffers = <_Buffer>{};
  final _pending = <Future<void>>{};
  static int _serial = 0;
  bool _acquired = false, _closed = false;

  @override
  Future<void> initialize() async {
    await _Device.acquire();
    _acquired = true;
  }

  @override
  bool get running => !_closed && _acquired && engine.isInitialized;

  @override
  Future<void> enable() async {
    _requireDevice();
    await engine.startAudioDevice();
    // Device startup can succeed while the browser still blocks output.
    // The same check works on every platform and allows retry after a tap.
    final start = engine.getEngineTime();
    final timer = Stopwatch()..start();
    while (engine.getEngineTime() == start) {
      if (_closed || timer.elapsed > const Duration(seconds: 1)) {
        throw StateError('Audio output clock is suspended');
      }
      await Future<void>.delayed(const Duration(milliseconds: 16));
      _requireDevice();
    }
  }

  void _requireDevice() {
    if (!running) throw StateError('Audio device unavailable');
  }

  // Keep teardown from racing an outstanding decode, stop or disposal.
  void _track(Future<void> work) {
    _pending.add(work);
    unawaited(
      work.then<void>((_) {
        _pending.remove(work);
      }),
    );
  }

  void _cleanup(Future<void> work) {
    _track(
      work.catchError((Object error, StackTrace stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'game_audio',
          ),
        );
      }),
    );
  }

  @override
  Future<Object> load(AssetRef asset) {
    final work = _load(asset);
    _track(work.then<void>((_) {}, onError: (Object _, StackTrace _) {}));
    return work;
  }

  Future<_Buffer> _load(AssetRef asset) async {
    final key = asset.bundleKey;
    final data = await rootBundle.load(key);
    _requireDevice();
    final bytes = Uint8List.sublistView(data);
    final source = await engine.loadMem('GameAudio/${_serial++}/$key', bytes);
    final buffer = _Buffer(this, source);
    _buffers.add(buffer);
    if (_closed) {
      buffer.release();
      throw StateError('GameAudio closed during load');
    }
    return buffer;
  }

  @override
  AudioVoice start(
    Object buffer, {
    required bool loop,
    required double offset,
    required double gain,
    required double fade,
    required void Function() ended,
    required void Function() failed,
  }) {
    _requireDevice();
    final source = (buffer as _Buffer).source;
    final handle = engine.play(
      source,
      volume: gain * fade,
      looping: loop,
      paused: true,
    );
    final voice = _Voice(this, handle, gain, fade);
    try {
      voice.events = source.soundEvents.listen(
        (event) {
          if (voice.stopped) return;
          if (event.event == SoundEventType.soundDisposed) {
            failed();
          } else if (event.handle == handle) {
            loop ? failed() : ended();
          }
        },
        onDone: () {
          if (!voice.stopped) failed();
        },
      );
      engine.setInaudibleBehavior(handle, true, false);
      if (offset > 0) {
        final us = (offset * Duration.microsecondsPerSecond).round();
        final length = engine.getLength(source).inMicroseconds;
        engine.seek(
          handle,
          Duration(microseconds: loop && length > 0 ? us % length : us),
        );
      }
      engine.setPause(handle, false);
      return voice;
    } catch (_) {
      voice.stop();
      rethrow;
    }
  }

  @override
  Future<void> close() async {
    _closed = true;
    try {
      for (final buffer in _buffers.toList()) {
        buffer.release();
      }
      while (_pending.isNotEmpty) {
        await Future.wait(_pending.toList());
      }
    } finally {
      if (_acquired) {
        _acquired = false;
        _Device.release();
      }
    }
  }
}

final class _Buffer implements ReleasableAudioBuffer {
  _Buffer(this.backend, this.source);
  final _SoLoudAudio backend;
  final AudioSource source;
  @override
  void release() {
    if (backend._buffers.remove(this) && backend.engine.isInitialized) {
      backend._cleanup(backend.engine.disposeSource(source));
    }
  }
}

final class _Voice implements AudioVoice {
  _Voice(this.backend, this.handle, this.gain, double fade)
    : from = fade,
      target = fade;
  final _SoLoudAudio backend;
  SoLoud get engine => backend.engine;
  final SoundHandle handle;
  StreamSubscription<StreamSoundEvent>? events;
  bool stopped = false;
  double gain, from, target;
  Duration span = Duration.zero;
  final clock = Stopwatch();

  @override
  double get position =>
      engine.getPosition(handle).inMicroseconds /
      Duration.microsecondsPerSecond;

  double get fade {
    if (span == Duration.zero || clock.elapsed >= span) return target;
    return from +
        (target - from) *
            (clock.elapsedMicroseconds / span.inMicroseconds).clamp(0.0, 1.0);
  }

  @override
  void setGain(double value) {
    gain = value;
    if (!engine.getIsValidVoiceHandle(handle)) return;
    engine.setVolume(handle, gain * fade);
    final remaining = span - clock.elapsed;
    if (remaining > Duration.zero) {
      engine.fadeVolume(handle, gain * target, remaining);
    }
  }

  @override
  void ramp(double value, Duration duration) {
    from = fade;
    target = value;
    span = duration;
    clock
      ..reset()
      ..start();
    setGain(gain);
  }

  @override
  void stop() {
    if (stopped) return;
    stopped = true;
    clock.stop();
    unawaited(events?.cancel());
    if (engine.isInitialized && engine.getIsValidVoiceHandle(handle)) {
      backend._cleanup(engine.stop(handle));
    }
  }
}
