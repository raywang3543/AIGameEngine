import 'package:vector_math/vector_math.dart' as vm;

import 'block.dart';

/// Placeholder texture-atlas layout for blocks: a small grid of solid-color
/// tiles, one per distinct block face, standing in until a real PBR pack
/// replaces it. The (block, face) -> tile mapping and the per-tile colors live
/// together here so the mesher can emit per-face UVs and the atlas texture can
/// be generated to match (see `generateSolidColorAtlasPixels`).
abstract final class BlockTextures {
  /// Atlas grid parameters (must match the packed atlas in
  /// assets/textures/block_atlas.png and how it is wrapped in a `TextureAtlas`;
  /// see tools/pack_block_atlas.dart).
  static const int tileSize = 256;
  static const int padding = 8;
  static const int columns = 4;

  // Tile indices into the atlas, row-major (matching TextureAtlas indexing).
  static const int _grassTop = 0;
  static const int _grassSide = 1;
  static const int _dirt = 2;
  static const int _stone = 3;
  static const int _sand = 4;
  static const int _snow = 5;
  static const int _woodTop = 6;
  static const int _woodSide = 7;
  static const int _leaves = 8;
  static const int _water = 9;
  static const int _craftTop = 10;
  static const int _craftSide = 11;
  static const int _shortGrass = 12;
  static const int _dandelion = 13;
  static const int _poppy = 14;

  /// One RGBA color (0..1) per tile, indexed by tile. Feeds
  /// `generateSolidColorAtlasPixels`. Faces that differ (grass top vs side,
  /// wood end vs bark) get distinct colors so the atlas is visibly in use.
  static final List<vm.Vector4> tileColors = [
    vm.Vector4(0.30, 0.60, 0.24, 1), // grass top
    vm.Vector4(0.42, 0.45, 0.26, 1), // grass side
    vm.Vector4(0.52, 0.37, 0.24, 1), // dirt
    vm.Vector4(0.50, 0.50, 0.52, 1), // stone
    vm.Vector4(0.80, 0.74, 0.50, 1), // sand
    vm.Vector4(0.95, 0.96, 0.98, 1), // snow
    vm.Vector4(0.62, 0.47, 0.30, 1), // wood top (end grain)
    vm.Vector4(0.40, 0.28, 0.16, 1), // wood side (bark)
    vm.Vector4(0.18, 0.40, 0.16, 1), // leaves
    vm.Vector4(0.20, 0.40, 0.75, 1), // water
    vm.Vector4(0.60, 0.45, 0.26, 1), // crafting table top
    vm.Vector4(0.50, 0.36, 0.20, 1), // crafting table side
    vm.Vector4(0.28, 0.47, 0.22, 1), // short grass
    vm.Vector4(0.95, 0.83, 0.22, 1), // dandelion
    vm.Vector4(0.82, 0.16, 0.12, 1), // poppy
  ];

  /// Number of tiles (rows are derived from this and [columns]).
  static int get tileCount => tileColors.length;

  /// Rows needed to hold all tiles at [columns] wide.
  static int get rows => (tileCount + columns - 1) ~/ columns;

  static int get _cellSize => tileSize + 2 * padding;
  static int get _atlasWidth => columns * _cellSize;
  static int get _atlasHeight => rows * _cellSize;

  /// Maps a within-tile coordinate ([u], [v] in `[0, 1]`, top-left origin) to
  /// an atlas-space UV for [tile], inset past the padding gutter so sampling
  /// stays inside the tile. This is the pure-data twin of
  /// `TextureAtlas.tileUv`, computed from the compile-time grid constants so the
  /// mesher can run on a worker isolate (which cannot hold the GPU atlas). The
  /// grid here must match the `TextureAtlas` the renderer builds from these same
  /// constants; both derive from [columns]/[rows]/[tileSize]/[padding].
  static (double, double) tileUv(int tile, double u, double v) {
    final col = tile % columns;
    final row = tile ~/ columns;
    final x0 = col * _cellSize + padding;
    final y0 = row * _cellSize + padding;
    final w = _atlasWidth.toDouble();
    final h = _atlasHeight.toDouble();
    final minU = x0 / w;
    final minV = y0 / h;
    final maxU = (x0 + tileSize) / w;
    final maxV = (y0 + tileSize) / h;
    return (minU + (maxU - minU) * u, minV + (maxV - minV) * v);
  }

  /// Tile index for [blockId]'s [faceIndex]. The face index matches the
  /// mesher's face order: 4 = +Y (top), 5 = -Y (bottom), the rest are sides.
  static int tileFor(int blockId, int faceIndex) {
    final top = faceIndex == 4;
    final bottom = faceIndex == 5;
    switch (blockId) {
      case Block.grass:
        return top
            ? _grassTop
            : bottom
            ? _dirt
            : _grassSide;
      case Block.dirt:
        return _dirt;
      case Block.stone:
        return _stone;
      case Block.sand:
        return _sand;
      case Block.snow:
        return _snow;
      case Block.wood:
        return (top || bottom) ? _woodTop : _woodSide;
      case Block.leaves:
        return _leaves;
      case Block.water:
        return _water;
      case Block.craftingTable:
        return top
            ? _craftTop
            : bottom
            ? _dirt
            : _craftSide;
      case Block.shortGrass:
        return _shortGrass;
      case Block.dandelion:
        return _dandelion;
      case Block.poppy:
        return _poppy;
      default:
        return _stone;
    }
  }
}
