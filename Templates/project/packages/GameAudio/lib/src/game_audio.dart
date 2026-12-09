import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:game_asset/game_asset.dart';

import 'audio_catalog.dart';
import 'audio_source_cache.dart';
import 'audio_state.dart';
import 'backend/backend.dart';
import 'backend/soloud_backend.dart';

final class SoundPlayback {
  SoundPlayback._(this.cueId, this._stop);
  final String cueId;
  void Function()? _stop;
  final _done = Completer<SoundEndReason>();
  Future<SoundEndReason> get done => _done.future;
  Future<void> stop() async {
    _stop?.call();
  }
}

final class _Music {
  _Music(this.id, this.cue, this.entry, this.buffer);
  final String id;
  final MusicCue cue;
  final SourceEntry entry;
  final Object buffer;
  AudioVoice? voice;
  double offset = 0;

  void stopVoice() {
    final current = voice;
    voice = null;
    current?.stop();
  }
}

final class _Sound {
  _Sound(this.handle, this.entry, this.priority, this.gain);
  final SoundPlayback handle;
  final SourceEntry entry;
  final int priority;
  final double gain;
  late AudioVoice voice;
}

/// A command can be invalidated while its shared source continues loading.
final class _Request {
  final _cancelled = Completer<AudioErrorCode>();
  AudioErrorCode? reason;
  void cancel(AudioErrorCode code) {
    if (reason != null) return;
    reason = code;
    _cancelled.complete(code);
  }

  Future<Object> wait(Future<Object> buffer, String id) => Future.any([
    buffer,
    _cancelled.future.then<Object>(
      (code) => throw AudioException(code, cueId: id),
    ),
  ]);
}

final class GameAudio {
  GameAudio({
    required AudioCatalog catalog,
    int maxVoices = 16,
    AudioMix initialMix = const AudioMix(),
  }) : this.withBackend(
         createBackend(),
         catalog: catalog,
         maxVoices: maxVoices,
         initialMix: initialMix,
       );

  @visibleForTesting
  GameAudio.withBackend(
    this._backend, {
    required this.catalog,
    this.maxVoices = 16,
    AudioMix initialMix = const AudioMix(),
  }) : _mix = initialMix,
       _cache = SourceCache(_backend) {
    if (maxVoices < 1) throw ArgumentError.value(maxVoices, 'maxVoices');
    _mix.validate();
  }
  final AudioBackend _backend;
  final SourceCache _cache;
  final AudioCatalog catalog;
  final int maxVoices;
  final _changes = StreamController<AudioSnapshot>.broadcast();
  final _sounds = <_Sound>{};
  final _soundRequests = <_Request>{}, _preloads = <_Request>{};
  _Request? _musicRequest;
  Future<void>? _initializing, _enabling, _closing;
  AudioMix _mix;
  var _output = AudioOutputState.uninitialized;
  var _musicState = MusicState.idle;
  bool _suspended = false, _autoResume = false;
  _Music? _music, _retiring;
  Timer? _fadeTimer;

  AudioSnapshot get snapshot =>
      AudioSnapshot(_mix, _output, _suspended, _music?.id, _musicState);
  Stream<AudioSnapshot> get changes => _changes.stream;
  void _emit() => _changes.add(snapshot);
  void _alive() {
    if (_output == AudioOutputState.disposed) {
      throw StateError('GameAudio is disposed');
    }
  }

  void _ready() {
    _alive();
    if (_suspended) throw const AudioException(AudioErrorCode.suspended);
    if (_output == AudioOutputState.uninitialized ||
        _output == AudioOutputState.initializing) {
      throw StateError('Initialize GameAudio first');
    }
    if (_output != AudioOutputState.ready || !_backend.running) {
      throw const AudioException(AudioErrorCode.needsGesture);
    }
  }

  Future<void> initialize() {
    _alive();
    if (_initializing != null) return _initializing!;
    if (_output != AudioOutputState.uninitialized) return Future.value();
    _output = AudioOutputState.initializing;
    _emit();
    return _initializing = _init().whenComplete(() => _initializing = null);
  }

  Future<void> _init() async {
    try {
      await _backend.initialize();
      _alive();
      _output = AudioOutputState.needsGesture;
      _emit();
    } catch (error) {
      if (_output == AudioOutputState.disposed) rethrow;
      _output = AudioOutputState.uninitialized;
      _emit();
      throw AudioException(AudioErrorCode.initializationFailed, cause: error);
    }
  }

  Future<void> enableOutput() {
    _alive();
    if (_suspended) throw const AudioException(AudioErrorCode.suspended);
    if (_output != AudioOutputState.needsGesture &&
        _output != AudioOutputState.ready) {
      throw StateError('Initialize GameAudio first');
    }
    if (_enabling != null) return _enabling!;
    if (_output == AudioOutputState.ready && _backend.running) {
      return Future.value();
    }
    return _enabling = _enable().whenComplete(() => _enabling = null);
  }

  Future<void> _enable() async {
    try {
      await _backend.enable();
    } catch (error) {
      _alive();
      _output = AudioOutputState.needsGesture;
      _emit();
      throw AudioException(AudioErrorCode.needsGesture, cause: error);
    }
    _alive();
    _output = AudioOutputState.ready;
    _emit();
    if (!_suspended && _autoResume) await resumeMusic();
  }

  Future<Object> _load(SourceEntry entry, String id, _Request request) async {
    try {
      return await request.wait(entry.buffer, id);
    } catch (error) {
      if (request.reason case final code?) {
        throw AudioException(code, cueId: id);
      }
      throw AudioException(
        AudioErrorCode.assetLoadFailed,
        cueId: id,
        cause: error,
      );
    }
  }

  Future<void> preload(Iterable<String> ids) async {
    _ready();
    final assets = <(String, AssetRef)>[];
    for (final id in ids) {
      assets.add((id, catalog.assetFor(id)));
    }
    await Future.wait(
      assets.map((pair) async {
        final request = _Request();
        _preloads.add(request);
        final entry = _cache.acquire(pair.$2);
        try {
          await _load(entry, pair.$1, request);
        } finally {
          _preloads.remove(request);
          _cache.release(entry);
        }
      }),
    );
  }

  Future<void> unload(String id) async {
    _alive();
    _cache.unload(catalog.assetFor(id).bundleKey);
  }

  void _invalidateMusic() {
    _musicRequest?.cancel(AudioErrorCode.cancelled);
    _musicRequest = null;
  }

  Future<MusicPlayResult> playMusic(
    String id, {
    Duration crossfade = Duration.zero,
    bool restart = false,
  }) async {
    _ready();
    if (crossfade.isNegative) throw ArgumentError.value(crossfade, 'crossfade');
    final cue = catalog.musicFor(id);
    _invalidateMusic();
    if (!restart && _music?.id == id && _musicState != MusicState.failed) {
      return MusicPlayResult.unchanged;
    }
    final request = _musicRequest = _Request();
    final entry = _cache.acquire(cue.asset);
    var adopted = false;
    try {
      final buffer = await _load(entry, id, request);
      if (request.reason != null) return MusicPlayResult.superseded;
      _ready();
      final next = _Music(id, cue, entry, buffer);
      final fade = crossfade > Duration.zero;
      _clearRetiring();
      _startMusic(next, fade ? 0 : 1);
      final old = _music;
      _music = next;
      adopted = true;
      _autoResume = false;
      _musicState = MusicState.playing;
      if (fade) next.voice!.ramp(1, crossfade);
      if (old != null) {
        if (fade && old.voice != null) {
          _retiring = old;
          old.voice!.ramp(0, crossfade);
          _fadeTimer = Timer(crossfade, _clearRetiring);
        } else {
          _dropMusic(old);
        }
      }
      _emit();
      return MusicPlayResult.started;
    } catch (error) {
      if (request.reason != null) return MusicPlayResult.superseded;
      rethrow;
    } finally {
      if (!adopted) _cache.release(entry);
      if (identical(_musicRequest, request)) _musicRequest = null;
    }
  }

  void _startMusic(_Music track, double fade) {
    try {
      late final AudioVoice voice;
      voice = _backend.start(
        track.buffer,
        loop: track.cue.loop,
        offset: track.offset,
        gain: track.cue.gain * _mix.musicLevel,
        fade: fade,
        failed: () => _finishMusicVoice(track, voice, MusicState.failed),
        ended: () => _finishMusicVoice(track, voice, MusicState.idle),
      );
      track.voice = voice;
    } catch (error) {
      throw AudioException(
        AudioErrorCode.playbackFailed,
        cueId: track.id,
        cause: error,
      );
    }
  }

  void _finishMusicVoice(_Music track, AudioVoice voice, MusicState state) {
    if (!identical(track.voice, voice)) return;
    if (identical(track, _retiring)) {
      _clearRetiring();
      return;
    }
    if (!identical(track, _music)) return;
    if (state == MusicState.failed) {
      track.stopVoice();
      if (!_backend.running) _output = AudioOutputState.needsGesture;
    } else {
      _dropMusic(track);
      _music = null;
    }
    _clearRetiring();
    _musicState = state;
    _emit();
  }

  void _dropMusic(_Music track) {
    track.stopVoice();
    _cache.release(track.entry);
  }

  void _clearRetiring() {
    _fadeTimer?.cancel();
    _fadeTimer = null;
    final track = _retiring;
    _retiring = null;
    if (track != null) _dropMusic(track);
  }

  void _pause() {
    _invalidateMusic();
    _clearRetiring();
    final track = _music;
    if (track == null || track.voice == null) return;
    track.offset = track.voice!.position;
    track.stopVoice();
    _musicState = MusicState.paused;
  }

  Future<void> pauseMusic() async {
    _alive();
    _autoResume = false;
    _pause();
    _emit();
  }

  Future<void> resumeMusic() async {
    _alive();
    if (_musicState != MusicState.paused) return;
    _ready();
    _autoResume = false;
    try {
      _startMusic(_music!, 1);
      _musicState = MusicState.playing;
    } catch (_) {
      _musicState = MusicState.failed;
      rethrow;
    } finally {
      _emit();
    }
  }

  void _stopMusic() {
    _invalidateMusic();
    _clearRetiring();
    _autoResume = false;
    final track = _music;
    _music = null;
    if (track != null) _dropMusic(track);
    _musicState = MusicState.idle;
  }

  Future<void> stopMusic() async {
    _alive();
    _stopMusic();
    _emit();
  }

  Future<SoundPlayback?> playSound(
    String id, {
    double gain = 1,
    int? priority,
  }) async {
    _ready();
    checkGain(gain, 'gain');
    final cue = catalog.soundFor(id);
    final rank = priority ?? cue.priority;
    checkPriority(rank);
    final request = _Request();
    _soundRequests.add(request);
    final entry = _cache.acquire(cue.asset);
    var adopted = false;
    try {
      final buffer = await _load(entry, id, request);
      if (request.reason case final code?) {
        throw AudioException(code, cueId: id);
      }
      _ready();
      if (_sounds.length >= maxVoices) {
        final victim = _sounds.reduce(
          (a, b) => a.priority <= b.priority ? a : b,
        );
        if (rank < victim.priority) return null;
        _finish(victim, SoundEndReason.replaced);
      }
      late final _Sound sound;
      final handle = SoundPlayback._(
        id,
        () => _finish(sound, SoundEndReason.stopped),
      );
      sound = _Sound(handle, entry, rank, gain * cue.gain);
      try {
        sound.voice = _backend.start(
          buffer,
          loop: false,
          offset: 0,
          gain: sound.gain * _mix.soundLevel,
          fade: 1,
          ended: () => _finish(sound, SoundEndReason.completed),
          failed: () => _finish(sound, SoundEndReason.failed),
        );
      } catch (error) {
        throw AudioException(
          AudioErrorCode.playbackFailed,
          cueId: id,
          cause: error,
        );
      }
      _sounds.add(sound);
      adopted = true;
      return handle;
    } finally {
      _soundRequests.remove(request);
      if (!adopted) _cache.release(entry);
    }
  }

  void _finish(_Sound sound, SoundEndReason reason) {
    if (!_sounds.remove(sound)) return;
    sound.voice.stop();
    _cache.release(sound.entry);
    sound.handle._stop = null;
    sound.handle._done.complete(reason);
  }

  void _stopSounds(SoundEndReason reason, AudioErrorCode code) {
    for (final request in _soundRequests) {
      request.cancel(code);
    }
    for (final sound in _sounds.toList()) {
      _finish(sound, reason);
    }
  }

  Future<void> stopAllSounds() async {
    _alive();
    _stopSounds(SoundEndReason.stopped, AudioErrorCode.cancelled);
  }

  Future<void> setMix(AudioMix mix) async {
    _alive();
    mix.validate();
    _mix = mix;
    for (final track in [_music, _retiring].nonNulls) {
      track.voice?.setGain(track.cue.gain * mix.musicLevel);
    }
    for (final sound in _sounds) {
      sound.voice.setGain(sound.gain * mix.soundLevel);
    }
    _emit();
  }

  Future<void> suspend() async {
    _alive();
    if (_suspended) return;
    _suspended = true;
    _autoResume = _musicState == MusicState.playing;
    _pause();
    _stopSounds(SoundEndReason.interrupted, AudioErrorCode.suspended);
    _emit();
  }

  Future<void> resume() async {
    _alive();
    if (!_suspended) return;
    _suspended = false;
    if (_output == AudioOutputState.ready && !_backend.running) {
      _output = AudioOutputState.needsGesture;
    }
    _emit();
    if (_autoResume && _output == AudioOutputState.ready) await resumeMusic();
  }

  Future<void> dispose() => _closing ??= _dispose();
  Future<void> _dispose() async {
    _output = AudioOutputState.disposed;
    _stopMusic();
    _stopSounds(SoundEndReason.disposed, AudioErrorCode.cancelled);
    for (final request in _preloads) {
      request.cancel(AudioErrorCode.cancelled);
    }
    _cache.clear();
    _emit();
    try {
      try {
        await _initializing;
      } catch (_) {
        /* Initialization was cancelled. */
      }
      await _backend.close();
    } finally {
      await _changes.close();
    }
  }
}
