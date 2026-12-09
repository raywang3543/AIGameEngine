import 'package:game_asset/game_asset.dart';

import 'audio_state.dart';

void checkPriority(int value) {
  if (value < 0 || value > 100) throw ArgumentError.value(value, 'priority');
}

void _checkAsset(AssetRef asset) {
  if (asset.category != AssetCategory.audio) {
    throw ArgumentError.value(asset, 'asset', 'Expected audio asset');
  }
  if (asset.relativePath.toLowerCase().endsWith('.json')) {
    throw ArgumentError.value(
      asset.relativePath,
      'asset',
      'Expected an audio file such as MP3, WAV or OGG',
    );
  }
}

final class MusicCue {
  MusicCue(this.asset, {this.loop = true, this.gain = 1}) {
    _checkAsset(asset);
    checkGain(gain, 'gain');
  }
  final AssetRef asset;
  final bool loop;
  final double gain;
}

final class SoundCue {
  SoundCue(this.asset, {this.gain = 1, this.priority = 50}) {
    _checkAsset(asset);
    checkGain(gain, 'gain');
    checkPriority(priority);
  }
  final AssetRef asset;
  final double gain;
  final int priority;
}

final class AudioCatalog {
  AudioCatalog({
    Map<String, MusicCue> music = const {},
    Map<String, SoundCue> sounds = const {},
  }) : music = Map.unmodifiable(music),
       sounds = Map.unmodifiable(sounds) {
    final ids = <String>{};
    for (final id in [...music.keys, ...sounds.keys]) {
      if (id.isEmpty || id.trim() != id || !ids.add(id)) {
        throw ArgumentError.value(id, 'id');
      }
    }
  }
  final Map<String, MusicCue> music;
  final Map<String, SoundCue> sounds;
  MusicCue musicFor(String id) =>
      music[id] ?? (throw ArgumentError.value(id, 'music'));
  SoundCue soundFor(String id) =>
      sounds[id] ?? (throw ArgumentError.value(id, 'sound'));
  AssetRef assetFor(String id) =>
      music[id]?.asset ??
      sounds[id]?.asset ??
      (throw ArgumentError.value(id, 'id'));
}
