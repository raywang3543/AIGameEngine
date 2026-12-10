import '../noise/fast_noise_lite.dart';
import '../voxel/block.dart';
import '../voxel/chunk.dart';
import 'chunk_pos.dart';

/// Terrain from a 2D heightmap of layered noise, shaped and surfaced by
/// biomes, flooded with water up to sea level, carved with caves, and
/// decorated with trees and surface plants.
///
/// Biomes come from three low-frequency climate fields:
///  * A mountain-region mask picks where ranges rise; inside a range a ridged
///    noise (1 - |n|) sharpens crests into peaks. Elsewhere rolling hills.
///  * Snow is alpine: it starts high (just under the cloud layer), patchy over
///    bare rock at first, and fully engulfs the mountain a few blocks up.
///    Temperature nudges the snow line a little either way.
///  * Moisture (with temperature) picks the ground cover and vegetation:
///    hot + dry is sandy desert (no plants), wet is dense forest, dry scrub
///    grows almost nothing, and cold taiga keeps trees sparse.
///
/// Fully deterministic from [seed] (web-safe hashing in [FastNoiseLite]), so a
/// chunk regenerates identically. Caves and decoration are pure functions of
/// (seed, world position) too, so no cross-chunk decoration pass is needed.
///
/// Caves are two independent systems, both carved out of solid ground:
///  * Spaghetti tunnels: the intersection band of two 3D noise fields
///    (|a| < t and |b| < t traces winding tubes along the surfaces where both
///    fields cross zero). The threshold t widens with depth, so tunnels start
///    as narrow surface entrances and open up underground.
///  * Caverns: a third, lower-frequency field past a threshold that relaxes
///    with depth, so roomy chambers appear near the bottom of the world.
class TerrainGenerator {
  TerrainGenerator({this.seed = 1337})
    : _hills = FastNoiseLite(seed: seed)
        ..noiseType = NoiseType.openSimplex2
        ..fractalType = FractalType.fbm
        ..octaves = 4
        ..frequency = 1.0 / 220.0,
      _mountains = FastNoiseLite(seed: seed + 1)
        ..noiseType = NoiseType.openSimplex2
        ..fractalType = FractalType.fbm
        ..octaves = 3
        ..frequency = 1.0 / 520.0,
      _caveA = FastNoiseLite(seed: seed + 2)
        ..noiseType = NoiseType.openSimplex2
        ..fractalType = FractalType.fbm
        ..octaves = 2
        ..frequency = 1.0 / 70.0,
      _caveB = FastNoiseLite(seed: seed + 3)
        ..noiseType = NoiseType.openSimplex2
        ..fractalType = FractalType.fbm
        ..octaves = 2
        ..frequency = 1.0 / 70.0,
      _cavern = FastNoiseLite(seed: seed + 4)
        ..noiseType = NoiseType.openSimplex2
        ..fractalType = FractalType.fbm
        ..octaves = 3
        ..frequency = 1.0 / 130.0,
      _temperature = FastNoiseLite(seed: seed + 5)
        ..noiseType = NoiseType.openSimplex2
        ..fractalType = FractalType.fbm
        ..octaves = 3
        ..frequency = 1.0 / 700.0,
      _moisture = FastNoiseLite(seed: seed + 6)
        ..noiseType = NoiseType.openSimplex2
        ..fractalType = FractalType.fbm
        ..octaves = 3
        ..frequency = 1.0 / 460.0,
      _ridges = FastNoiseLite(seed: seed + 7)
        ..noiseType = NoiseType.openSimplex2
        ..fractalType = FractalType.fbm
        ..octaves = 2
        ..frequency = 1.0 / 150.0;

  final int seed;
  final FastNoiseLite _hills;
  final FastNoiseLite _mountains;
  final FastNoiseLite _caveA;
  final FastNoiseLite _caveB;
  final FastNoiseLite _cavern;
  final FastNoiseLite _temperature;
  final FastNoiseLite _moisture;
  final FastNoiseLite _ridges;

  static const int seaLevel = 26;

  /// Nominal snow altitude at neutral temperature, kept just below the cloud
  /// layer so only real peaks carry snow. The local snow line shifts by
  /// [_snowLineTemperatureSwing] blocks across the temperature range.
  static const int snowLine = 78;
  static const int _snowLineTemperatureSwing = 10;

  /// Blocks of bare rock exposed just below the snow cap.
  static const int _rockBandDepth = 6;

  /// Height of the patchy transition above the snow line: snow coverage ramps
  /// from sparse patches over rock to fully engulfing the mountain.
  static const int _snowFullDepth = 8;

  static const int _baseHeight = 27;

  // Caves. Tunnels carve where both cave fields sit inside a +/- threshold
  // band; the threshold ramps from _tunnelSurfaceWidth at the surface to
  // _tunnelDeepWidth once _tunnelRampDepth blocks down, so entrances pierce
  // the surface but stay narrow. The Y coordinate is scaled so tunnels run
  // flatter than tall (walkable, not chimneys). Caverns open below sea level,
  // with a threshold that relaxes with depth.
  static const double _tunnelYScale = 1.8;
  static const double _tunnelSurfaceWidth = 0.028;
  static const double _tunnelDeepWidth = 0.075;
  static const int _tunnelRampDepth = 12;
  static const double _cavernYScale = 2.4;
  static const int _cavernStartBelowSurface = 8;
  static const int _bedrockFloor = 2;

  // Tree scatter: a column grows a tree only when its hash clears the biome's
  // density gate and is the local maximum within a (2*_treeSpacing+1) square,
  // which keeps trees apart without any placement state. The forest gate is
  // the loosest of the biome gates, so it doubles as the cheap first reject.
  static const double _treeGateForest = 0.62;
  static const double _treeGatePlains = 0.82;
  static const double _treeGateScrub = 0.96;
  static const double _treeGateTaiga = 0.93;
  static const int _treeSpacing = 3;

  // Fractal noise concentrates around 0 and rarely nears +/-1, which would
  // make the extreme biomes (desert, tundra) vanishingly rare; stretching the
  // fields before the clamp lets the extremes occur at believable rates.
  static const double _climateStretch = 1.6;

  /// Temperature at world column (wx, wz), in [-1, 1].
  double temperatureAt(int wx, int wz) =>
      (_temperature.getNoise2(wx.toDouble(), wz.toDouble()) * _climateStretch)
          .clamp(-1.0, 1.0);

  /// Moisture at world column (wx, wz), in [-1, 1].
  double moistureAt(int wx, int wz) =>
      (_moisture.getNoise2(wx.toDouble(), wz.toDouble()) * _climateStretch)
          .clamp(-1.0, 1.0);

  /// How strongly the column at (wx, wz) sits inside a mountain range, in
  /// [0, 1] (a smoothstep over the region mask, so ranges fade in from the
  /// surrounding hills with no seam).
  double mountainRegionAt(int wx, int wz) {
    final m = _mountains.getNoise2(wx.toDouble(), wz.toDouble());
    final t = ((m - 0.28) / 0.45).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  /// The local snow altitude for the column at (wx, wz).
  int snowLineAt(int wx, int wz) => _snowLineFor(temperatureAt(wx, wz));

  int _snowLineFor(double temperature) =>
      snowLine + (temperature * _snowLineTemperatureSwing).round();

  /// Top solid Y of the terrain column at world (wx, wz).
  int columnHeight(int wx, int wz) {
    final hills = _hills.getNoise2(wx.toDouble(), wz.toDouble()); // [-1, 1]
    var h = _baseHeight + hills * 10.0;
    final region = mountainRegionAt(wx, wz);
    if (region > 0.0) {
      // Ridged detail: 1 - |n| folds the noise into sharp crests; squaring
      // hollows the flanks so peaks stand apart instead of forming a plateau.
      final ridge = 1.0 - _ridges.getNoise2(wx.toDouble(), wz.toDouble()).abs();
      h += region * (10.0 + ridge * ridge * 48.0);
    }
    return h.round().clamp(1, 255);
  }

  /// The ground-cover block for a column of [height] at (wx, wz): sand up to
  /// the beach, snow above the local snow line (patchy over rock at first,
  /// total once [_snowFullDepth] blocks past it), bare rock just below it,
  /// desert sand where hot and dry, grass otherwise.
  int surfaceBlockAt(int wx, int wz, int height) {
    if (height <= seaLevel) return Block.sand; // beach / seabed
    final temperature = temperatureAt(wx, wz);
    final snowAt = _snowLineFor(temperature);
    if (height >= snowAt) {
      // Coverage ramps 0 -> 1 across the transition band, dithered by an
      // independent hash stream so the snow creeps in as patches over rock.
      final coverage = (height - snowAt + 1) / (_snowFullDepth + 1);
      if (coverage >= 1.0 || _hash01(wx * 11 + 5, wz * 11 + 23) < coverage) {
        return Block.snow;
      }
      return Block.stone;
    }
    if (height >= snowAt - _rockBandDepth) return Block.stone;
    if (temperature > 0.45 && moistureAt(wx, wz) < 0.1) return Block.sand;
    return Block.grass;
  }

  /// The biome's tree-density gate for the column at (wx, wz); a hash below
  /// the gate grows nothing. Only meaningful on grass ground cover.
  double _treeGateAt(int wx, int wz) {
    if (temperatureAt(wx, wz) < -0.55) return _treeGateTaiga;
    final moisture = moistureAt(wx, wz);
    if (moisture > 0.2) return _treeGateForest;
    if (moisture < -0.45) return _treeGateScrub;
    return _treeGatePlains;
  }

  /// Whether the column at world (wx, wz) grows a tree. Deterministic from
  /// the seed: the column hash must clear the biome's density gate, the
  /// ground cover must be grass, and the hash must be the local maximum among
  /// its neighbors so trees stay spaced apart.
  bool hasTreeAt(int wx, int wz) {
    final h = _hash01(wx, wz);
    if (h < _treeGateForest) return false; // cheapest reject, loosest gate
    if (h < _treeGateAt(wx, wz)) return false;
    final surface = columnHeight(wx, wz);
    if (surfaceBlockAt(wx, wz, surface) != Block.grass) return false;
    for (var dz = -_treeSpacing; dz <= _treeSpacing; dz++) {
      for (var dx = -_treeSpacing; dx <= _treeSpacing; dx++) {
        if (dx == 0 && dz == 0) continue;
        if (_hash01(wx + dx, wz + dz) >= h) return false;
      }
    }
    return true;
  }

  /// Trunk height (in wood blocks) for the tree at (wx, wz). 4 to 6.
  int treeHeight(int wx, int wz) =>
      4 + (_hash01(wx * 7 + 11, wz * 7 + 17) * 3).floor().clamp(0, 2);

  /// Whether the solid block at world (wx, wy, wz) is carved out by a cave.
  /// Pure function of (seed, position), so every chunk (and the tree/plant
  /// stamping in any chunk) agrees on it without cross-chunk access.
  /// [surface] is the column height at (wx, wz).
  bool isCarved(int wx, int wy, int wz, int surface) {
    if (wy <= _bedrockFloor) return false; // keep a floor under the world
    // Keep the sea/beach floor sealed: carving it would open dry pockets
    // under the (unsimulated) water column.
    // TODO(caves): shoreline tunnels can still expose a standing water wall
    // sideways; a flood/adjacency guard needs water simulation to do better.
    if (surface <= seaLevel + 1 && wy >= surface - 3) return false;

    final x = wx.toDouble(), z = wz.toDouble();
    // Spaghetti tunnels, width ramping down toward the surface.
    final depth = surface - wy;
    final f = (depth / _tunnelRampDepth).clamp(0.0, 1.0);
    final t =
        _tunnelSurfaceWidth + (_tunnelDeepWidth - _tunnelSurfaceWidth) * f;
    final ty = wy * _tunnelYScale;
    final a = _caveA.getNoise3(x, ty, z);
    if (a.abs() < t) {
      final b = _caveB.getNoise3(x, ty, z);
      if (b.abs() < t) return true;
    }

    // Caverns: deep rooms that grow with depth.
    if (wy < seaLevel && depth > _cavernStartBelowSurface) {
      final deepness = ((seaLevel - wy) / 24.0).clamp(0.0, 1.0);
      final threshold = 0.62 - 0.14 * deepness;
      if (_cavern.getNoise3(x, wy * _cavernYScale, z) > threshold) return true;
    }
    return false;
  }

  /// Deterministic web-safe hash of a column to [0, 1). All arithmetic is
  /// forced through `toSigned(32)` so native and web agree (same discipline as
  /// the noise port).
  double _hash01(int wx, int wz) {
    var h = (wx * 374761393 + wz * 668265263 + seed * 362437).toSigned(32);
    h = (h ^ (h >> 13)).toSigned(32);
    h = (h * 1274126177).toSigned(32);
    h = (h ^ (h >> 16)).toSigned(32);
    return (h & 0x7fffffff) / 0x80000000;
  }

  Chunk generate(ChunkPos pos) {
    final chunk = Chunk();
    final baseX = pos.x << kChunkBits;
    final baseY = pos.y << kChunkBits;
    final baseZ = pos.z << kChunkBits;

    for (var lz = 0; lz < kChunkSize; lz++) {
      final wz = baseZ + lz;
      for (var lx = 0; lx < kChunkSize; lx++) {
        final wx = baseX + lx;
        final height = columnHeight(wx, wz);
        final surfaceId = surfaceBlockAt(wx, wz, height);
        final soilId = _soilFor(surfaceId);

        for (var ly = 0; ly < kChunkSize; ly++) {
          final wy = baseY + ly;
          final id = _blockAt(wy, height, surfaceId, soilId);
          if (id == Block.air) continue;
          if (id != Block.water && isCarved(wx, wy, wz, height)) continue;
          chunk.setBlock(lx, ly, lz, id);
        }
      }
    }

    void put(int x, int y, int z, int id, {bool onlyAir = false}) {
      final lx = x - baseX, ly = y - baseY, lz = z - baseZ;
      if (lx < 0 || lx >= kChunkSize) return;
      if (ly < 0 || ly >= kChunkSize) return;
      if (lz < 0 || lz >= kChunkSize) return;
      if (onlyAir && chunk.getBlock(lx, ly, lz) != Block.air) return;
      chunk.setBlock(lx, ly, lz, id);
    }

    int blockAt(int x, int y, int z) {
      final lx = x - baseX, ly = y - baseY, lz = z - baseZ;
      if (lx < 0 || lx >= kChunkSize) return -1;
      if (ly < 0 || ly >= kChunkSize) return -1;
      if (lz < 0 || lz >= kChunkSize) return -1;
      return chunk.getBlock(lx, ly, lz);
    }

    _stampTreesInto(put, baseX, baseZ);
    _stampPlantsInto(put, blockAt, baseX, baseZ);
    return chunk;
  }

  /// Generates the full vertical stack of [stackY] chunks for column
  /// (cx, cz) in one pass. Per-column work (climate, height, ground cover,
  /// tree and plant placement) runs once for the whole stack instead of once
  /// per chunk, and the block loop stops at each column's surface instead of
  /// walking the sky, so a stack generates several times faster than its
  /// chunks would separately. Produces byte-identical blocks to calling
  /// [generate] per chunk.
  List<Chunk> generateStack(int cx, int cz, int stackY) {
    final chunks = List<Chunk>.generate(stackY, (_) => Chunk());
    final baseX = cx << kChunkBits;
    final baseZ = cz << kChunkBits;
    final maxY = stackY << kChunkBits;

    for (var lz = 0; lz < kChunkSize; lz++) {
      final wz = baseZ + lz;
      for (var lx = 0; lx < kChunkSize; lx++) {
        final wx = baseX + lx;
        final height = columnHeight(wx, wz);
        final surfaceId = surfaceBlockAt(wx, wz, height);
        final soilId = _soilFor(surfaceId);
        // Everything above the surface (and the sea) is air; skip it.
        final top = height > seaLevel ? height : seaLevel;
        final end = (top + 1) < maxY ? (top + 1) : maxY;
        for (var wy = 0; wy < end; wy++) {
          final id = _blockAt(wy, height, surfaceId, soilId);
          if (id == Block.air) continue;
          if (id != Block.water && isCarved(wx, wy, wz, height)) continue;
          chunks[wy >> kChunkBits].setBlock(lx, wy & kChunkMask, lz, id);
        }
      }
    }

    void put(int x, int y, int z, int id, {bool onlyAir = false}) {
      final lx = x - baseX, lz = z - baseZ;
      if (lx < 0 || lx >= kChunkSize) return;
      if (lz < 0 || lz >= kChunkSize) return;
      if (y < 0 || y >= maxY) return;
      final chunk = chunks[y >> kChunkBits];
      final ly = y & kChunkMask;
      if (onlyAir && chunk.getBlock(lx, ly, lz) != Block.air) return;
      chunk.setBlock(lx, ly, lz, id);
    }

    int blockAt(int x, int y, int z) {
      final lx = x - baseX, lz = z - baseZ;
      if (lx < 0 || lx >= kChunkSize) return -1;
      if (lz < 0 || lz >= kChunkSize) return -1;
      if (y < 0 || y >= maxY) return -1;
      return chunks[y >> kChunkBits].getBlock(lx, y & kChunkMask, lz);
    }

    _stampTreesInto(put, baseX, baseZ);
    _stampPlantsInto(put, blockAt, baseX, baseZ);
    return chunks;
  }

  /// What sits under the ground cover: sand under beaches and desert, solid
  /// rock under the bare band, dirt everywhere else.
  static int _soilFor(int surfaceId) => switch (surfaceId) {
    Block.sand => Block.sand,
    Block.stone => Block.stone,
    _ => Block.dirt,
  };

  // Surface plant scatter, gated on an independent hash stream from the tree
  // gate. Wet ground (forest floor) grows tufts a few times denser than the
  // plains; flowers stay rare everywhere.
  static const double _plantGrassGate = 0.90;
  static const double _plantGrassGateForest = 0.80;
  static const double _plantDandelionGate = 0.885;
  static const double _plantPoppyGate = 0.87;

  /// Scatters short grass and flowers on grass surfaces of the 16x16 column
  /// footprint at ([baseX], [baseZ]), writing through [put] (which clips to
  /// the target chunk or stack). Runs after trees so an occupied cell (trunk,
  /// read through [blockAt], -1 outside the target volume) blocks the plant,
  /// and skips columns whose surface a cave carved away.
  void _stampPlantsInto(
    void Function(int x, int y, int z, int id, {bool onlyAir}) put,
    int Function(int x, int y, int z) blockAt,
    int baseX,
    int baseZ,
  ) {
    for (var lz = 0; lz < kChunkSize; lz++) {
      final wz = baseZ + lz;
      for (var lx = 0; lx < kChunkSize; lx++) {
        final wx = baseX + lx;
        final h = _hash01(wx * 5 + 13, wz * 5 + 29);
        if (h < _plantGrassGateForest) continue; // cheapest reject
        final surface = columnHeight(wx, wz);
        if (surfaceBlockAt(wx, wz, surface) != Block.grass) continue;
        final forest = moistureAt(wx, wz) > 0.2;
        if (h < _plantPoppyGate && !forest) continue;
        if (isCarved(wx, surface, wz, surface)) continue; // ground carved away
        // Outside the target volume (-1) or an occupied cell (tree trunk).
        if (blockAt(wx, surface + 1, wz) != Block.air) continue;
        // The flower bands are shared; the forest floor adds an extra tuft
        // band below them (down to _plantGrassGateForest).
        final id = h >= _plantGrassGate
            ? Block.shortGrass
            : h >= _plantDandelionGate
            ? Block.dandelion
            : h >= _plantPoppyGate
            ? Block.poppy
            : Block.shortGrass;
        put(wx, surface + 1, wz, id);
      }
    }
  }

  /// Maximum horizontal reach of a tree's canopy from its trunk, in blocks.
  static const int _treeReach = 2;

  /// Stamps every tree whose canopy can reach into the 16x16 column footprint
  /// at ([baseX], [baseZ]), writing through [put] (which clips to the target
  /// chunk or stack). Deterministic and self-contained, so a streamed chunk
  /// needs no cross-chunk decoration pass: a tree rooted just outside the
  /// footprint still lands its overhanging leaves here, and the same tree
  /// assembles consistently across the chunks its trunk and canopy span.
  void _stampTreesInto(
    void Function(int x, int y, int z, int id, {bool onlyAir}) put,
    int baseX,
    int baseZ,
  ) {
    for (
      var wz = baseZ - _treeReach;
      wz < baseZ + kChunkSize + _treeReach;
      wz++
    ) {
      for (
        var wx = baseX - _treeReach;
        wx < baseX + kChunkSize + _treeReach;
        wx++
      ) {
        if (hasTreeAt(wx, wz)) {
          _stampTreeInto(put, wx, wz, treeHeight(wx, wz));
        }
      }
    }
  }

  void _stampTreeInto(
    void Function(int x, int y, int z, int id, {bool onlyAir}) put,
    int wx,
    int wz,
    int height,
  ) {
    final surface = columnHeight(wx, wz);
    // No tree over a cave entrance (its ground block was carved away). The
    // check is deterministic, so every chunk the canopy spans agrees.
    if (isCarved(wx, surface, wz, surface)) return;
    final trunkTop = surface + height;

    // Two wide leaf layers around the top of the trunk (5x5, corners trimmed).
    for (final wy in [trunkTop - 1, trunkTop]) {
      for (var dz = -2; dz <= 2; dz++) {
        for (var dx = -2; dx <= 2; dx++) {
          if (dx.abs() == 2 && dz.abs() == 2) continue;
          put(wx + dx, wy, wz + dz, Block.leaves, onlyAir: true);
        }
      }
    }
    // A 3x3 layer above, then a plus-shaped cap.
    for (var dz = -1; dz <= 1; dz++) {
      for (var dx = -1; dx <= 1; dx++) {
        put(wx + dx, trunkTop + 1, wz + dz, Block.leaves, onlyAir: true);
      }
    }
    put(wx, trunkTop + 2, wz, Block.leaves, onlyAir: true);
    put(wx - 1, trunkTop + 2, wz, Block.leaves, onlyAir: true);
    put(wx + 1, trunkTop + 2, wz, Block.leaves, onlyAir: true);
    put(wx, trunkTop + 2, wz - 1, Block.leaves, onlyAir: true);
    put(wx, trunkTop + 2, wz + 1, Block.leaves, onlyAir: true);

    // Trunk last so it overwrites any leaf that landed in its column.
    for (var wy = surface + 1; wy <= trunkTop; wy++) {
      put(wx, wy, wz, Block.wood);
    }
  }

  int _blockAt(int wy, int height, int surfaceId, int soilId) {
    if (wy > height) {
      return wy <= seaLevel ? Block.water : Block.air;
    }
    final depth = height - wy;
    if (depth == 0) return surfaceId;
    if (depth <= 3) return soilId;
    return Block.stone;
  }
}
