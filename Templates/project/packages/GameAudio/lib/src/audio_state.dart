enum AudioOutputState {
  uninitialized,
  initializing,
  needsGesture,
  ready,
  disposed,
}

enum MusicState { idle, playing, paused, failed }

enum MusicPlayResult { started, unchanged, superseded }

enum SoundEndReason {
  completed,
  stopped,
  replaced,
  interrupted,
  disposed,
  failed,
}

enum AudioErrorCode {
  initializationFailed,
  needsGesture,
  suspended,
  assetLoadFailed,
  playbackFailed,
  cancelled,
}

final class AudioException implements Exception {
  const AudioException(this.code, {this.cueId, this.cause});
  final AudioErrorCode code;
  final String? cueId;
  final Object? cause;
  @override
  String toString() => 'AudioException($code, $cueId, $cause)';
}

void checkGain(double value, String name) {
  if (!value.isFinite || value < 0 || value > 1) {
    throw ArgumentError.value(value, name);
  }
}

final class AudioMix {
  const AudioMix({
    this.master = 1,
    this.music = 1,
    this.sfx = 1,
    this.masterMuted = false,
    this.musicMuted = false,
    this.sfxMuted = false,
  });
  final double master, music, sfx;
  final bool masterMuted, musicMuted, sfxMuted;

  void validate() {
    checkGain(master, 'master');
    checkGain(music, 'music');
    checkGain(sfx, 'sfx');
  }

  double get musicLevel => masterMuted || musicMuted ? 0 : master * music;
  double get soundLevel => masterMuted || sfxMuted ? 0 : master * sfx;
  AudioMix copyWith({
    double? master,
    double? music,
    double? sfx,
    bool? masterMuted,
    bool? musicMuted,
    bool? sfxMuted,
  }) => AudioMix(
    master: master ?? this.master,
    music: music ?? this.music,
    sfx: sfx ?? this.sfx,
    masterMuted: masterMuted ?? this.masterMuted,
    musicMuted: musicMuted ?? this.musicMuted,
    sfxMuted: sfxMuted ?? this.sfxMuted,
  );
}

final class AudioSnapshot {
  const AudioSnapshot(
    this.mix,
    this.output,
    this.isSuspended,
    this.musicId,
    this.musicState,
  );
  final AudioMix mix;
  final AudioOutputState output;
  final bool isSuspended;
  final String? musicId;
  final MusicState musicState;
}
