import 'package:vector_math/vector_math.dart' as vm;

/// Which pass a block's faces render in. The mesher groups a chunk's faces by
/// layer and the renderer gives each layer its own material:
///  * [opaque]: solid cubes, no alpha.
///  * [cutout]: alpha-tested foliage (leaves), drawn in the opaque pass with a
///    per-fragment discard so the leaf silhouette shows through.
///  * [translucent]: alpha-blended (water), drawn in the depth-sorted
///    translucent pass so blocks behind it show through.
enum RenderLayer { opaque, cutout, translucent }

/// Block type ids. Air is 0 so a zero-filled chunk is empty.
///
/// A deliberately small registry that grows into a data-driven table (per-face
/// atlas tiles, hardness, tool class, drops) as the game fills in.
abstract final class Block {
  static const int air = 0;
  static const int grass = 1;
  static const int dirt = 2;
  static const int stone = 3;
  static const int sand = 4;
  static const int snow = 5;
  static const int water = 6;
  static const int wood = 7;
  static const int leaves = 8;
  static const int craftingTable = 9;
  static const int shortGrass = 10;
  static const int dandelion = 11;
  static const int poppy = 12;

  static const int count = 13;

  /// Whether a block is present at all (occupies its cell for meshing,
  /// raycasting, and placement). Water is solid here so the player rests on
  /// the surface for now; whether it hides a neighbor face is decided
  /// separately by [hidesNeighbors], and whether the player collides with it
  /// by [isCollidable].
  static bool isSolid(int id) => id != air;

  /// Whether a block renders as two crossed quads (plants) instead of a cube.
  /// Cross blocks are minable and block placement into their cell, but the
  /// player and drops pass through them.
  static bool isCross(int id) =>
      id == shortGrass || id == dandelion || id == poppy;

  /// Whether the player (and drops) collide with this block. Plants don't.
  static bool isCollidable(int id) => isSolid(id) && !isCross(id);

  /// Whether a block hides the face of a different block behind it. Opaque
  /// cubes do; water is see-through, so faces behind water still render and
  /// the seabed shows through the translucent surface. Leaves are alpha-cut-out
  /// with see-through texels, so a solid face behind them must render or the
  /// sky shows through the ground beside a canopy (leaf-against-leaf faces are
  /// still culled by the mesher's same-id rule, keeping the canopy a shell).
  /// Cross blocks hide nothing (the ground and walls behind a flower must
  /// render).
  static bool hidesNeighbors(int id) =>
      isSolid(id) && id != water && id != leaves && !isCross(id);

  /// Which render pass [id]'s faces belong to.
  static RenderLayer renderLayer(int id) {
    if (id == water) return RenderLayer.translucent;
    if (id == leaves || isCross(id)) return RenderLayer.cutout;
    return RenderLayer.opaque;
  }

  /// Flat base color per block, RGB in linear-ish [0, 1]. Phase 1 has no
  /// texture atlas yet, so the mesher tints faces from this plus a per-face
  /// direction shade (see the mesher). Indexable by block id.
  static final List<vm.Vector3> _baseColor = [
    vm.Vector3(0, 0, 0), // air (unused)
    vm.Vector3(0.36, 0.62, 0.30), // grass
    vm.Vector3(0.52, 0.37, 0.24), // dirt
    vm.Vector3(0.50, 0.50, 0.52), // stone
    vm.Vector3(0.80, 0.74, 0.50), // sand
    vm.Vector3(0.95, 0.96, 0.98), // snow
    vm.Vector3(0.20, 0.40, 0.75), // water
    vm.Vector3(0.45, 0.31, 0.17), // wood
    vm.Vector3(0.18, 0.40, 0.16), // leaves
    vm.Vector3(0.55, 0.40, 0.22), // crafting table
    vm.Vector3(0.28, 0.47, 0.22), // short grass
    vm.Vector3(0.95, 0.83, 0.22), // dandelion
    vm.Vector3(0.82, 0.16, 0.12), // poppy
  ];

  static vm.Vector3 baseColor(int id) => _baseColor[id];

  static const List<String> _names = [
    'air',
    'grass',
    'dirt',
    'stone',
    'sand',
    'snow',
    'water',
    'wood',
    'leaves',
    'crafting table',
    'short grass',
    'dandelion',
    'poppy',
  ];

  static String name(int id) => _names[id];
}
