import 'dart:typed_data';

import 'package:vector_math/vector_math.dart' as vm;

import 'block.dart';
import 'block_textures.dart';
import 'chunk.dart';

/// The six face neighbors of a chunk, used so boundary faces are culled
/// against the adjacent chunk's blocks instead of meshing a seam. A null
/// neighbor is treated as air (the edge of the generated world), so its
/// boundary faces are emitted.
class ChunkNeighbors {
  const ChunkNeighbors({
    this.negX,
    this.posX,
    this.negY,
    this.posY,
    this.negZ,
    this.posZ,
  });

  const ChunkNeighbors.none()
    : negX = null,
      posX = null,
      negY = null,
      posY = null,
      negZ = null,
      posZ = null;

  final Chunk? negX;
  final Chunk? posX;
  final Chunk? negY;
  final Chunk? posY;
  final Chunk? negZ;
  final Chunk? posZ;
}

/// CPU mesh output for a chunk: interleave-free arrays ready for
/// `MeshGeometry.fromArrays`. Plain typed data with no GPU handles, so it
/// transfers back from a worker isolate that meshed it (see ChunkWorkerPool).
class ChunkMeshData {
  ChunkMeshData({
    required this.positions,
    required this.normals,
    required this.colors,
    required this.texCoords,
    required this.indices,
    required this.bounds,
  });

  final Float32List positions;
  final Float32List normals;
  final Float32List colors;

  /// Per-vertex atlas UVs (2 per vertex), from the block-texture grid. Sampled
  /// only when the material has an atlas texture bound; otherwise [colors]
  /// (per-vertex block albedo) drives shading.
  final Float32List texCoords;

  /// Already width-packed on the worker (Uint16List when the vertex count
  /// fits, Uint32List otherwise), so the engine's index pass-through skips
  /// its scan on the UI thread.
  final List<int> indices;

  /// Covering AABB of [positions] as (minX, minY, minZ, maxX, maxY, maxZ),
  /// computed on the worker so node construction skips its position scan.
  final Float32List bounds;

  int get vertexCount => positions.length ~/ 3;
  int get triangleCount => indices.length ~/ 3;
  bool get isEmpty => indices.isEmpty;
}

/// A chunk's geometry split by [RenderLayer], since each layer needs a distinct
/// material (opaque, alpha-cut-out leaves, alpha-blended water). A layer is null
/// when the chunk has no faces in it.
class ChunkMesh {
  ChunkMesh({this.opaque, this.cutout, this.translucent});

  final ChunkMeshData? opaque;
  final ChunkMeshData? cutout;
  final ChunkMeshData? translucent;

  bool get isEmpty => opaque == null && cutout == null && translucent == null;

  int get triangleCount =>
      (opaque?.triangleCount ?? 0) +
      (cutout?.triangleCount ?? 0) +
      (translucent?.triangleCount ?? 0);
}

/// Growable per-layer vertex/index buffers, finalized into a [ChunkMeshData].
class _LayerBuffers {
  final List<double> positions = [];
  final List<double> normals = [];
  final List<double> colors = [];
  final List<double> texCoords = [];
  final List<int> indices = [];

  ChunkMeshData? build() {
    if (indices.isEmpty) return null;
    // Everything main-thread-hostile happens here, on the worker: the arrays
    // become typed (typed data crosses the isolate boundary as one memcpy,
    // a growable list element by element), the indices pick their width, and
    // the covering AABB is scanned so the engine skips its own scan.
    final pos = Float32List.fromList(positions);
    final vertexCount = pos.length ~/ 3;
    var minX = double.infinity, minY = double.infinity, minZ = double.infinity;
    var maxX = -double.infinity,
        maxY = -double.infinity,
        maxZ = -double.infinity;
    for (var i = 0; i < pos.length; i += 3) {
      final x = pos[i], y = pos[i + 1], z = pos[i + 2];
      if (x < minX) minX = x;
      if (y < minY) minY = y;
      if (z < minZ) minZ = z;
      if (x > maxX) maxX = x;
      if (y > maxY) maxY = y;
      if (z > maxZ) maxZ = z;
    }
    return ChunkMeshData(
      positions: pos,
      normals: Float32List.fromList(normals),
      colors: Float32List.fromList(colors),
      texCoords: Float32List.fromList(texCoords),
      indices: vertexCount <= 0xFFFF
          ? Uint16List.fromList(indices)
          : Uint32List.fromList(indices),
      bounds: Float32List.fromList([minX, minY, minZ, maxX, maxY, maxZ]),
    );
  }
}

/// Builds a standalone mesh for a single block [id] (dropped items, icons):
/// the full cube, or the plant cross for cross blocks, with the block's atlas
/// tile UVs and base color, centered on the origin and scaled to [size].
ChunkMeshData buildBlockMesh(int id, {double size = 1.0}) {
  final buffers = _LayerBuffers();
  final base = Block.baseColor(id);
  if (Block.isCross(id)) {
    _emitCross(buffers, 0, 0, 0, base, BlockTextures.tileFor(id, 0));
  } else {
    for (var fi = 0; fi < _faces.length; fi++) {
      _emitFace(
        buffers,
        0,
        0,
        0,
        _faces[fi],
        base,
        BlockTextures.tileFor(id, fi),
      );
    }
  }
  // Cell space (0..1 corners) to centered, scaled item space.
  for (var i = 0; i < buffers.positions.length; i++) {
    buffers.positions[i] = (buffers.positions[i] - 0.5) * size;
  }
  return buffers.build()!;
}

/// The 8 corners of a unit voxel, offsets from its minimum corner. Ordered to
/// match flutter_scene's `buildCuboidArrays`, so the face winding below lands
/// on the engine's front-face convention without guesswork.
const List<List<int>> _cornerOffset = [
  [0, 0, 0], // 0
  [1, 0, 0], // 1
  [1, 1, 0], // 2
  [0, 1, 0], // 3
  [0, 0, 1], // 4
  [1, 0, 1], // 5
  [1, 1, 1], // 6
  [0, 1, 1], // 7
];

/// One cube face: the neighbor cell to test for occlusion, the four corner
/// indices wound (a, b, c, d) per the engine convention, and the outward
/// normal. The normal drives real sun/sky lighting (the chunk material is lit),
/// so no fake per-face shading is baked into the mesh.
class _Face {
  const _Face(this.nx, this.ny, this.nz, this.corners, this.normal);
  final int nx, ny, nz;
  final List<int> corners;
  final List<double> normal;
}

const List<_Face> _faces = [
  _Face(0, 0, -1, [0, 1, 2, 3], [0, 0, -1]), // -Z
  _Face(1, 0, 0, [1, 5, 6, 2], [1, 0, 0]), // +X
  _Face(0, 0, 1, [5, 4, 7, 6], [0, 0, 1]), // +Z
  _Face(-1, 0, 0, [4, 0, 3, 7], [-1, 0, 0]), // -X
  _Face(0, 1, 0, [3, 2, 6, 7], [0, 1, 0]), // +Y (top)
  _Face(0, -1, 0, [4, 5, 1, 0], [0, -1, 0]), // -Y (bottom)
];

/// The block id at a coordinate that may step one cell outside [chunk] into a
/// neighbor. Face offsets are unit vectors, so at most one axis is out of
/// range. A missing neighbor reads as air.
int _blockAt(Chunk chunk, ChunkNeighbors n, int x, int y, int z) {
  Chunk? c = chunk;
  if (x < 0) {
    c = n.negX;
    x = kChunkMask;
  } else if (x >= kChunkSize) {
    c = n.posX;
    x = 0;
  }
  if (y < 0) {
    c = n.negY;
    y = kChunkMask;
  } else if (y >= kChunkSize) {
    c = n.posY;
    y = 0;
  }
  if (z < 0) {
    c = n.negZ;
    z = kChunkMask;
  } else if (z >= kChunkSize) {
    c = n.posZ;
    z = 0;
  }
  if (c == null) return Block.air;
  return c.getBlock(x, y, z);
}

/// Whether the block [neighborId] across a face hides that face of [currentId].
/// Opaque cubes and leaves hide anything behind them; water hides only more
/// water (so the seabed shows through the translucent surface, but internal
/// water faces are still culled).
bool _occludes(int neighborId, int currentId) =>
    Block.hidesNeighbors(neighborId) || neighborId == currentId;

/// Builds a culled (hidden-face) mesh for [chunk]: a face is emitted only when
/// the neighbor across it is non-solid, sampling [neighbors] across chunk
/// boundaries so there are no seams. Vertices are in chunk-local space; the
/// caller positions the chunk via its node transform. Each vertex carries both
/// the block base color (albedo) and the atlas tile UV; the material decides
/// which drives shading (`vertexColorWeight`), so meshing is independent of
/// whether the atlas texture has loaded and needs no GPU handle (it runs on a
/// worker isolate).
ChunkMesh buildChunkMesh(Chunk chunk, ChunkNeighbors neighbors) {
  final opaque = _LayerBuffers();
  final cutout = _LayerBuffers();
  final translucent = _LayerBuffers();
  _meshChunkInto(chunk, neighbors, 0, opaque, cutout, translucent);
  return ChunkMesh(
    opaque: opaque.build(),
    cutout: cutout.build(),
    translucent: translucent.build(),
  );
}

/// Builds one culled mesh for a whole vertical [stack] of chunks (index =
/// chunk y), vertices in column-local space (y carries each chunk's offset),
/// so the entire column renders as a single node. Vertical neighbors come
/// from the stack itself, so faces between stacked chunks are culled
/// internally; [negX]/[posX]/[negZ]/[posZ] are the neighbor columns' stacks
/// (null at the world edge). A null stack entry is treated as air.
ChunkMesh buildColumnMesh(
  List<Chunk?> stack, {
  List<Chunk?>? negX,
  List<Chunk?>? posX,
  List<Chunk?>? negZ,
  List<Chunk?>? posZ,
}) {
  final opaque = _LayerBuffers();
  final cutout = _LayerBuffers();
  final translucent = _LayerBuffers();
  for (var cy = 0; cy < stack.length; cy++) {
    final chunk = stack[cy];
    if (chunk == null) continue;
    final neighbors = ChunkNeighbors(
      negX: negX?[cy],
      posX: posX?[cy],
      negY: cy > 0 ? stack[cy - 1] : null,
      posY: cy + 1 < stack.length ? stack[cy + 1] : null,
      negZ: negZ?[cy],
      posZ: posZ?[cy],
    );
    _meshChunkInto(
      chunk,
      neighbors,
      cy << kChunkBits,
      opaque,
      cutout,
      translucent,
    );
  }
  return ChunkMesh(
    opaque: opaque.build(),
    cutout: cutout.build(),
    translucent: translucent.build(),
  );
}

/// How many chunk columns a render group spans per side. Streaming, meshing,
/// and rendering all work in whole 2x2-column groups (one worker job and one
/// render node per group), which quarters the per-item CPU cost of every
/// render pass relative to per-column nodes.
const int kGroupSize = 2;

/// Builds one culled mesh for a [kGroupSize] x [kGroupSize] block of chunk
/// columns, vertices in group-local space, so the whole group renders as a
/// single node. [columns] is indexed `dz * kGroupSize + dx` (a null column is
/// treated as air, as is a null chunk within a stack). Faces between member
/// columns are culled internally; the border stacks ([negX]/[posX] indexed by
/// dz, [negZ]/[posZ] indexed by dx) cull the group's outer faces against the
/// neighbor groups (null at the edge of the loaded world).
ChunkMesh buildGroupMesh(
  List<List<Chunk?>?> columns, {
  List<List<Chunk?>?>? negX,
  List<List<Chunk?>?>? posX,
  List<List<Chunk?>?>? negZ,
  List<List<Chunk?>?>? posZ,
}) {
  final opaque = _LayerBuffers();
  final cutout = _LayerBuffers();
  final translucent = _LayerBuffers();
  const g = kGroupSize;

  List<Chunk?>? columnAt(int dx, int dz) {
    // Inside the group, the member column; outside (one step at most, from a
    // face-neighbor lookup), the matching border stack.
    if (dx < 0) return negX?[dz];
    if (dx >= g) return posX?[dz];
    if (dz < 0) return negZ?[dx];
    if (dz >= g) return posZ?[dx];
    return columns[dz * g + dx];
  }

  for (var dz = 0; dz < g; dz++) {
    for (var dx = 0; dx < g; dx++) {
      final stack = columns[dz * g + dx];
      if (stack == null) continue;
      for (var cy = 0; cy < stack.length; cy++) {
        final chunk = stack[cy];
        if (chunk == null) continue;
        Chunk? at(List<Chunk?>? column, int y) =>
            column == null || y < 0 || y >= stack.length ? null : column[y];
        final neighbors = ChunkNeighbors(
          negX: at(columnAt(dx - 1, dz), cy),
          posX: at(columnAt(dx + 1, dz), cy),
          negY: cy > 0 ? stack[cy - 1] : null,
          posY: cy + 1 < stack.length ? stack[cy + 1] : null,
          negZ: at(columnAt(dx, dz - 1), cy),
          posZ: at(columnAt(dx, dz + 1), cy),
        );
        _meshChunkInto(
          chunk,
          neighbors,
          cy << kChunkBits,
          opaque,
          cutout,
          translucent,
          xOffset: dx << kChunkBits,
          zOffset: dz << kChunkBits,
        );
      }
    }
  }
  return ChunkMesh(
    opaque: opaque.build(),
    cutout: cutout.build(),
    translucent: translucent.build(),
  );
}

/// One chunk's meshing pass, emitting into shared per-layer buffers with the
/// chunk's offset within the merged unit applied to every vertex.
void _meshChunkInto(
  Chunk chunk,
  ChunkNeighbors neighbors,
  int yOffset,
  _LayerBuffers opaque,
  _LayerBuffers cutout,
  _LayerBuffers translucent, {
  int xOffset = 0,
  int zOffset = 0,
}) {
  _LayerBuffers buffersFor(RenderLayer layer) => switch (layer) {
    RenderLayer.opaque => opaque,
    RenderLayer.cutout => cutout,
    RenderLayer.translucent => translucent,
  };

  for (var y = 0; y < kChunkSize; y++) {
    for (var z = 0; z < kChunkSize; z++) {
      for (var x = 0; x < kChunkSize; x++) {
        final id = chunk.getBlock(x, y, z);
        if (!Block.isSolid(id)) continue;
        final base = Block.baseColor(id);
        final buffers = buffersFor(Block.renderLayer(id));

        if (Block.isCross(id)) {
          _emitCross(
            buffers,
            x + xOffset,
            y + yOffset,
            z + zOffset,
            base,
            BlockTextures.tileFor(id, 0),
          );
          continue;
        }

        for (var fi = 0; fi < _faces.length; fi++) {
          final face = _faces[fi];
          final neighbor = _blockAt(
            chunk,
            neighbors,
            x + face.nx,
            y + face.ny,
            z + face.nz,
          );
          if (_occludes(neighbor, id)) continue; // neighbor hides this face
          _emitFace(
            buffers,
            x + xOffset,
            y + yOffset,
            z + zOffset,
            face,
            base,
            BlockTextures.tileFor(id, fi),
          );
        }
      }
    }
  }
}

/// Within-tile UVs for a face quad's four corners, in the (a, b, c, d) winding
/// used below. The corners are wound bottom, bottom, top, top, so V is flipped
/// (top corners map to the tile's top, V = 0) to keep textures upright, for
/// example the grass fringe stays at the top of a side face.
const List<List<double>> _quadUv = [
  [0.0, 1.0],
  [1.0, 1.0],
  [1.0, 0.0],
  [0.0, 0.0],
];

/// Horizontal inset of a cross quad's endpoints from the cell corners, chosen
/// so each diagonal quad is exactly 1 block wide (the tile keeps its aspect).
const double _crossInset = 0.14644660940672627; // (1 - 1/sqrt(2)) / 2

/// Emits a plant as two crossed diagonal quads spanning the cell. The cutout
/// material is double-sided, so each diagonal needs only one quad. All
/// vertices use an up normal so the plant is lit like the ground it grows
/// from (a true per-face normal would light the two sides of a blade
/// differently and make the cross legible).
void _emitCross(
  _LayerBuffers buffers,
  int x,
  int y,
  int z,
  vm.Vector3 base,
  int tile,
) {
  const d = _crossInset;
  const e = 1.0 - _crossInset;
  // Two diagonals, each as (bottom, bottom, top, top) matching _quadUv.
  const quads = [
    [d, e, d, e], // x0, x1, z0, z1: corner (d, d) -> (e, e)
    [d, e, e, d], // corner (d, e) -> (e, d)
  ];
  for (final q in quads) {
    final start = buffers.positions.length ~/ 3;
    final corners = [
      [q[0], 0.0, q[2]],
      [q[1], 0.0, q[3]],
      [q[1], 1.0, q[3]],
      [q[0], 1.0, q[2]],
    ];
    for (var i = 0; i < 4; i++) {
      buffers.positions.add(x + corners[i][0]);
      buffers.positions.add(y + corners[i][1]);
      buffers.positions.add(z + corners[i][2]);
      buffers.normals.add(0.0);
      buffers.normals.add(1.0);
      buffers.normals.add(0.0);
      buffers.colors.add(base.x);
      buffers.colors.add(base.y);
      buffers.colors.add(base.z);
      buffers.colors.add(1.0);
      final (u, v) = BlockTextures.tileUv(tile, _quadUv[i][0], _quadUv[i][1]);
      buffers.texCoords.add(u);
      buffers.texCoords.add(v);
    }
    buffers.indices.add(start);
    buffers.indices.add(start + 3);
    buffers.indices.add(start + 1);
    buffers.indices.add(start + 3);
    buffers.indices.add(start + 2);
    buffers.indices.add(start + 1);
  }
}

void _emitFace(
  _LayerBuffers buffers,
  int x,
  int y,
  int z,
  _Face face,
  vm.Vector3 base,
  int tile,
) {
  final positions = buffers.positions;
  final start = positions.length ~/ 3;
  final r = base.x;
  final g = base.y;
  final b = base.z;

  for (var i = 0; i < 4; i++) {
    final c = _cornerOffset[face.corners[i]];
    positions.add((x + c[0]).toDouble());
    positions.add((y + c[1]).toDouble());
    positions.add((z + c[2]).toDouble());
    buffers.normals.add(face.normal[0].toDouble());
    buffers.normals.add(face.normal[1].toDouble());
    buffers.normals.add(face.normal[2].toDouble());
    buffers.colors.add(r);
    buffers.colors.add(g);
    buffers.colors.add(b);
    buffers.colors.add(1.0);
    final (u, v) = BlockTextures.tileUv(tile, _quadUv[i][0], _quadUv[i][1]);
    buffers.texCoords.add(u);
    buffers.texCoords.add(v);
  }

  // Two counter-clockwise triangles (a, d, b) and (d, c, b), matching
  // buildCuboidArrays.
  buffers.indices.add(start);
  buffers.indices.add(start + 3);
  buffers.indices.add(start + 1);
  buffers.indices.add(start + 3);
  buffers.indices.add(start + 2);
  buffers.indices.add(start + 1);
}
