import 'package:flutter_scene/scene.dart';

import 'atmosphere.dart';
import 'dashcraft/voxel/block_textures.dart';
import 'dashcraft/world/chunk_streamer.dart';
import 'dashcraft/world/world.dart';
import 'walker.dart';

/// Read-only traversal of Dashcraft's streamed terrain and shipped render rig.
class WoodlandValley {
  WoodlandValley._(this.scene, this.walker, this._streamer, this._atmosphere);

  final Scene scene;
  final WoodlandWalker walker;
  final ChunkStreamer _streamer;
  final WoodlandAtmosphere _atmosphere;

  static const _seed = 1337;
  static const _assets = 'assets/voxelWoodland';

  static Future<WoodlandValley> load() async {
    await Scene.initializeStaticResources();
    final [color, normal, roughness] = await Future.wait([
      Texture2D.fromAsset(
        '$_assets/block_atlas.png',
        sampling: const TextureSampling(maxMipmapLevels: 4),
      ),
      Texture2D.fromAsset(
        '$_assets/block_atlas_n.png',
        content: TextureContent.normal,
      ),
      Texture2D.fromAsset(
        '$_assets/block_atlas_mr.png',
        content: TextureContent.data,
        sampling: const TextureSampling(maxMipmapLevels: 4),
      ),
    ]);
    final water = await loadFmatMaterial('lib/voxelWoodland/water.fmat');
    final scene = Scene();
    final world = World(seed: _seed);
    final walker = WoodlandWalker(world);
    final streamer = ChunkStreamer(scene: scene, world: world, seed: _seed);
    try {
      final atmosphere = WoodlandAtmosphere(scene, world, _seed, water);
      streamer
        ..atlas = TextureAtlas(
          columns: BlockTextures.columns,
          rows: BlockTextures.rows,
          tileSize: BlockTextures.tileSize,
          padding: BlockTextures.padding,
          baseColor: color,
          normal: normal,
          metallicRoughness: roughness,
        )
        ..waterMaterial = water
        ..streamInitial(walker.position);
      await streamer.start();
      atmosphere.update(
        0.0,
        walker.position,
        walker.eyePosition,
        walker.viewDirection,
      );
      return WoodlandValley._(scene, walker, streamer, atmosphere);
    } catch (_) {
      streamer.dispose();
      scene.dispose();
      rethrow;
    }
  }

  void tick(
    double dt, {
    required int forward,
    required int strafe,
    required int yaw,
    required int pitch,
  }) {
    walker.update(dt, forward: forward, strafe: strafe, yaw: yaw, pitch: pitch);
    _streamer.update(walker.position);
    _atmosphere.update(
      dt,
      walker.position,
      walker.eyePosition,
      walker.viewDirection,
    );
  }

  void dispose() {
    _streamer.dispose();
    scene.dispose();
  }
}
