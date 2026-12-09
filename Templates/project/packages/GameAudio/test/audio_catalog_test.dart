import 'package:flutter_test/flutter_test.dart';
import 'package:game_asset/game_asset.dart';
import 'package:game_audio/game_audio.dart';

void main() {
  test('music and sound cues reject legacy JSON scores', () {
    for (final path in ['music/level.json', 'sfx/jump.JSON']) {
      final asset = AssetRef(AssetCategory.audio, path);
      expect(() => MusicCue(asset), throwsArgumentError);
      expect(() => SoundCue(asset), throwsArgumentError);
    }
  });

  test('the catalog resolves music and sound files by cue ID', () {
    final music = MusicCue(AssetRef(AssetCategory.audio, 'music/menu.mp3'));
    final sound = SoundCue(AssetRef(AssetCategory.audio, 'sfx/jump.wav'));
    final catalog = AudioCatalog(
      music: {'menu': music},
      sounds: {'jump': sound},
    );

    expect(catalog.musicFor('menu'), same(music));
    expect(catalog.soundFor('jump'), same(sound));
    expect(catalog.assetFor('menu'), same(music.asset));
    expect(catalog.assetFor('jump'), same(sound.asset));
    expect(() => catalog.assetFor('missing'), throwsArgumentError);
  });
}
