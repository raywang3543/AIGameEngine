import '../voxel/block.dart';
import '../voxel/chunk.dart';
import 'chunk_pos.dart';
import 'terrain_generator.dart';

/// Holds streamed chunks for mesh generation and read-only voxel queries.
class World {
  World({int seed = 1337}) : generator = TerrainGenerator(seed: seed);

  final TerrainGenerator generator;
  final Map<ChunkPos, Chunk> _chunks = {};

  Chunk? chunkAt(ChunkPos pos) => _chunks[pos];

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

  /// Unlike the raycast query, walking collision lets the viewer pass through
  /// plants.
  bool isCollidableWorld(int wx, int wy, int wz) =>
      Block.isCollidable(blockAtWorld(wx, wy, wz));
}
