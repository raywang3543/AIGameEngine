import '../voxel/block.dart';
import '../voxel/chunk.dart';
import '../voxel/mesher.dart';
import 'chunk_pos.dart';
import 'terrain_generator.dart';

/// Holds the loaded chunks and serves neighbor lookups for meshing. Phase 1
/// pre-generates a fixed grid; Phase 2 adds streaming and persistence behind
/// the same accessors.
class World {
  World({int seed = 1337}) : generator = TerrainGenerator(seed: seed);

  final TerrainGenerator generator;
  final Map<ChunkPos, Chunk> _chunks = {};

  Iterable<ChunkPos> get loadedPositions => _chunks.keys;
  int get chunkCount => _chunks.length;

  Chunk? chunkAt(ChunkPos pos) => _chunks[pos];

  /// Generates [pos] if absent and returns it. The generated chunk is
  /// self-contained (terrain plus any trees whose canopy reaches it), so it can
  /// stream in without a cross-chunk decoration pass.
  Chunk loadChunk(ChunkPos pos) =>
      _chunks.putIfAbsent(pos, () => generator.generate(pos));

  /// Inserts a chunk generated elsewhere (a worker isolate returns raw block
  /// data; the streamer wraps it and hands it here). Overwrites any existing
  /// chunk at [pos].
  void insertChunk(ChunkPos pos, Chunk chunk) => _chunks[pos] = chunk;

  /// Drops [pos] from memory (streaming it out). Returns whether it was loaded.
  bool unloadChunk(ChunkPos pos) => _chunks.remove(pos) != null;

  bool isLoaded(ChunkPos pos) => _chunks.containsKey(pos);

  /// Block id at a world-space block coordinate. Returns air for any column
  /// in an unloaded chunk.
  int blockAtWorld(int wx, int wy, int wz) {
    final chunk =
        _chunks[ChunkPos(wx >> kChunkBits, wy >> kChunkBits, wz >> kChunkBits)];
    if (chunk == null) return Block.air;
    return chunk.getBlock(wx & kChunkMask, wy & kChunkMask, wz & kChunkMask);
  }

  bool isSolidWorld(int wx, int wy, int wz) =>
      Block.isSolid(blockAtWorld(wx, wy, wz));

  /// Like [isSolidWorld] but false for blocks the player and drops pass
  /// through (plants). Physics queries use this; raycasting/placement keep
  /// [isSolidWorld] so plants stay targetable and their cell occupied.
  bool isCollidableWorld(int wx, int wy, int wz) =>
      Block.isCollidable(blockAtWorld(wx, wy, wz));

  /// Sets the block at a world coordinate (if its chunk is loaded) and returns
  /// the chunk positions whose mesh is affected: the edited chunk plus any
  /// loaded border-neighbor chunk the edit touches (a face/edge/corner block
  /// changes the neighbor's culled boundary faces). Returns an empty list when
  /// the chunk is not loaded or the block is unchanged.
  List<ChunkPos> setBlockWorld(int wx, int wy, int wz, int id) {
    final pos = ChunkPos(wx >> kChunkBits, wy >> kChunkBits, wz >> kChunkBits);
    final chunk = _chunks[pos];
    if (chunk == null) return const [];
    final lx = wx & kChunkMask;
    final ly = wy & kChunkMask;
    final lz = wz & kChunkMask;
    if (chunk.getBlock(lx, ly, lz) == id) return const [];
    chunk.setBlock(lx, ly, lz, id);

    final affected = <ChunkPos>[pos];
    void addNeighbor(int dx, int dy, int dz) {
      final n = pos.offset(dx, dy, dz);
      if (_chunks.containsKey(n)) affected.add(n);
    }

    if (lx == 0) addNeighbor(-1, 0, 0);
    if (lx == kChunkMask) addNeighbor(1, 0, 0);
    if (ly == 0) addNeighbor(0, -1, 0);
    if (ly == kChunkMask) addNeighbor(0, 1, 0);
    if (lz == 0) addNeighbor(0, 0, -1);
    if (lz == kChunkMask) addNeighbor(0, 0, 1);
    return affected;
  }

  /// Raw block write for world build/decoration: sets [id] at a world
  /// coordinate when its chunk is loaded, with no remesh bookkeeping. Returns
  /// false (a no-op) when the chunk is not loaded. Call before initial meshing.
  bool setGenerated(int wx, int wy, int wz, int id) {
    final chunk =
        _chunks[ChunkPos(wx >> kChunkBits, wy >> kChunkBits, wz >> kChunkBits)];
    if (chunk == null) return false;
    chunk.setBlock(wx & kChunkMask, wy & kChunkMask, wz & kChunkMask, id);
    return true;
  }

  /// The six face neighbors of [pos] that are currently loaded.
  ChunkNeighbors neighborsOf(ChunkPos pos) => ChunkNeighbors(
    negX: _chunks[pos.offset(-1, 0, 0)],
    posX: _chunks[pos.offset(1, 0, 0)],
    negY: _chunks[pos.offset(0, -1, 0)],
    posY: _chunks[pos.offset(0, 1, 0)],
    negZ: _chunks[pos.offset(0, 0, -1)],
    posZ: _chunks[pos.offset(0, 0, 1)],
  );
}
