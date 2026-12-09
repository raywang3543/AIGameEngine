import 'package:game_asset/game_asset.dart';

abstract interface class AudioBackend {
  Future<void> initialize();
  Future<void> enable();
  bool get running;
  Future<Object> load(AssetRef asset);
  AudioVoice start(
    Object buffer, {
    required bool loop,
    required double offset,
    required double gain,
    required double fade,
    required void Function() ended,
    required void Function() failed,
  });
  Future<void> close();
}

abstract interface class AudioVoice {
  double get position;
  void setGain(double gain);
  void ramp(double target, Duration duration);
  void stop();
}

abstract interface class ReleasableAudioBuffer {
  void release();
}
