import 'dart:typed_data';

/// Edge length of a cubic chunk, in blocks. Power of two so world<->chunk math
/// is shift/mask. 16 matches the design plan.
const int kChunkSize = 16;
const int kChunkBits = 4;
const int kChunkMask = kChunkSize - 1;
const int kChunkVolume = kChunkSize * kChunkSize * kChunkSize;

/// Dense block storage for one chunk.
///
/// Phase 1 uses a flat [Uint16List] (one id per voxel). The paletted,
/// compressed representation from the design plan replaces this later behind
/// the same accessors.
class Chunk {
  Chunk() : blocks = Uint16List(kChunkVolume);

  /// Wraps existing block storage (no copy). Used to rebuild a chunk from the
  /// raw array a worker isolate returns, or to view neighbor block data for
  /// meshing without copying it.
  Chunk.fromBlocks(this.blocks)
    : assert(blocks.length == kChunkVolume, 'wrong chunk volume');

  final Uint16List blocks;

  /// X-fastest linear index: `y*256 + z*16 + x`.
  static int index(int x, int y, int z) => (y << 8) | (z << 4) | x;

  int getBlock(int x, int y, int z) => blocks[index(x, y, z)];

  void setBlock(int x, int y, int z, int id) {
    blocks[index(x, y, z)] = id;
  }
}
