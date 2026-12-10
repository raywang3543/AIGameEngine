import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../voxel/chunk.dart';
import '../voxel/chunk_renderer.dart';
import '../voxel/mesher.dart';
import 'chunk_pos.dart';
import 'chunk_worker.dart';
import 'world.dart';

// Vertical chunk stack (terrain is bounded in Y). Tall enough that mountain
// peaks (which top out around y 106) keep headroom for their tree canopies.
const int kChunkStackY = 7;

// Render-distance bounds for [ChunkStreamer.renderRadius] (and its settings
// slider), in chunk columns. The floor keeps ground under the player; the
// ceiling caps the chunk count (radius 30 is ~26k chunk columns) so the
// slider cannot ask for more than memory and the streamer can reasonably
// hold.
const int kMinRenderRadius = 3;
const int kMaxRenderRadius = 30;

// The spawn ring (in groups) meshed synchronously before the first frame so
// there is ground underfoot immediately; the rest streams in.
const int _kInitialGroupRadius = 1;

// Main-isolate node-build time budget per frame, in microseconds. Building a
// group's Geometry and uploading it to the GPU is the expensive main-thread
// step, so it is budgeted by time (group nodes range from a few kilobytes to
// megabytes of geometry, and a count budget lets two large builds land in one
// frame, a visible hitch). At least one build always applies per frame so
// streaming progresses.
const int _kApplyBudgetMicros = 3000;

// Web-only: jobs the inline pool runs per frame (no isolates there). Kept small
// so a frame never processes the whole backlog at once.
const int _kWebPumpBudget = 1;

// Cap on jobs outstanding in the pool, so flying fast does not pile up an
// unbounded backlog; excess stays queued in the streamer and is re-prioritized
// as the player moves. Jobs are whole groups.
const int _kMaxInFlight = 32;

// Cap on job submissions per frame. Sending a mesh job copies its block
// arrays (hundreds of kilobytes per group) on the main isolate, so filling
// the whole in-flight window in one frame is a visible hitch; trickling the
// submissions costs no throughput once the pool is saturated.
const int _kMaxSubmitsPerFrame = 6;

// Self-heal: how often (in frames) to reconcile the streamer against the world,
// and how long a submitted job may stay pending before it is presumed lost (a
// worker exception, a dropped result, an isolate teardown) and re-driven. The
// threshold is generous so a merely backlogged job is not needlessly resubmitted
// (a stale resubmit is harmless, just wasteful). Without this, a single lost
// result strands a group forever, since the pending guard blocks resubmission.
const int _kReconcileInterval = 120;
const int _kPendingStaleFrames = 300;

/// A render group's horizontal coordinate (each step is [kGroupSize] chunk
/// columns).
typedef GroupPos = ({int x, int z});

/// Owns the loaded world's render nodes and drives streaming: it loads and
/// unloads [kGroupSize] x [kGroupSize] column groups around the player,
/// offloads generation and meshing to a [ChunkWorkerPool], and applies the
/// results (building GPU nodes) on the main isolate within a per-frame
/// budget.
///
/// Work is group-granular end to end: one generate job produces a group's
/// chunk stacks (the per-column terrain work still runs once per column), one
/// mesh job merges them into a single geometry, and one node renders it, so
/// the scene carries a render item per group (28 chunks) instead of per chunk.
/// Edits and the spawn ring mesh synchronously here; everything else streams.
class ChunkStreamer {
  ChunkStreamer({required this.scene, required this.world, required this.seed});

  final Scene scene;
  final World world;
  final int seed;

  final ChunkWorkerPool _pool = ChunkWorkerPool();

  // The rendered node per group (so an edit re-meshes just the affected
  // ones), and its triangle count for the live stats.
  final Map<GroupPos, Node> _nodes = {};
  final Map<GroupPos, int> _nodeTris = {};

  // Streaming state: the player's current chunk column, a distance-sorted queue
  // of groups to load, and the set of groups needing a (re)mesh.
  int? _colX;
  int? _colZ;
  final List<GroupPos> _loadQueue = [];
  final Set<GroupPos> _meshDirty = {};

  // Latest job issued per group (its id, and the frame it was submitted), so a
  // result that arrives after the group was unloaded, re-dirtied, or
  // synchronously remeshed is recognized as stale and discarded, and a job that
  // never returns can be presumed lost and re-driven. A group with no entry
  // has no in-flight job of that kind.
  final Map<GroupPos, ({int id, int frame})> _pendingGen = {};
  final Map<GroupPos, ({int id, int frame})> _pendingMesh = {};
  int _jobId = 0;

  // Groups whose latest mesh has been applied (a node built, or empty). Used
  // by the reconcile pass to tell a legitimately-empty group from one whose
  // mesh result was lost.
  final Set<GroupPos> _meshed = {};

  // Every loaded group, maintained incrementally at the two mutation sites
  // (generate apply and unload). Deriving it from the world's loaded chunk
  // positions is an O(chunks) walk that ran on every column crossing, a
  // steady hitch while flying at high render distances.
  final Set<GroupPos> _loadedGroupSet = {};

  // Monotonic frame counter, driving the periodic reconcile.
  int _frame = 0;

  // Mesh results drained from the pool but not yet applied (node build is
  // budgeted); held here across frames so nothing is lost.
  final Queue<MeshGroupResult> _readyMeshes = Queue();

  TextureAtlas? _atlas;
  Material? _waterMaterial;

  // Horizontal streaming radii in chunk columns. Groups load while any member
  // column is within [renderRadius] and unload once every member is two
  // columns past it (the gap is hysteresis so walking a boundary does not
  // thrash).
  int _renderRadius = 5;
  int get _unloadRadius => _renderRadius + 2;

  /// Render distance in chunk columns, clamped to
  /// [kMinRenderRadius]..[kMaxRenderRadius]. Raising it streams the new ring
  /// in; lowering it unloads everything past the new radius immediately.
  int get renderRadius => _renderRadius;
  set renderRadius(int value) {
    final clamped = value.clamp(kMinRenderRadius, kMaxRenderRadius);
    if (clamped == _renderRadius) return;
    _renderRadius = clamped;
    final cx = _colX, cz = _colZ;
    if (cx == null || cz == null) return; // not streaming yet
    _unloadFar(cx, cz);
    _enqueueAround(cx, cz);
  }

  /// Rendered group nodes and loaded chunks, for the stats HUD.
  int get groupsRendered => _nodes.length;
  int get chunksLoaded => world.loadedPositions.length;
  int get triangleCount {
    var total = 0;
    for (final t in _nodeTris.values) {
      total += t;
    }
    return total;
  }

  /// Streaming activity, for the loading stats HUD: groups waiting to be
  /// scheduled, groups generating or meshing in the pool, and finished meshes
  /// waiting for their budgeted node build.
  int get queuedGroups => _loadQueue.length;
  int get generatingGroups => _pendingGen.length;
  int get meshingGroups => _pendingMesh.length;
  int get pendingBuilds => _readyMeshes.length;
  bool get isStreaming =>
      _loadQueue.isNotEmpty ||
      _pendingGen.isNotEmpty ||
      _pendingMesh.isNotEmpty ||
      _readyMeshes.isNotEmpty ||
      _meshDirty.isNotEmpty;

  Future<void> start() => _pool.start();

  /// Sets the block atlas the chunk materials sample. The mesh already carries
  /// atlas UVs, so only the material changes; loaded groups are marked dirty
  /// to rebuild their nodes with it (a one-time burst when the atlas first
  /// loads).
  set atlas(TextureAtlas? atlas) {
    _atlas = atlas;
    for (final pos in _nodes.keys) {
      _meshDirty.add(pos);
    }
  }

  /// Sets the shared water material used by every chunk's translucent layer
  /// (null falls back to the built-in water). Loaded groups rebuild their
  /// nodes to pick it up, like an atlas swap.
  set waterMaterial(Material? material) {
    _waterMaterial = material;
    for (final pos in _nodes.keys) {
      _meshDirty.add(pos);
    }
  }

  vm.Vector3 _origin(GroupPos pos) => vm.Vector3(
    (pos.x * kGroupSize * kChunkSize).toDouble(),
    0.0,
    (pos.z * kGroupSize * kChunkSize).toDouble(),
  );

  static int columnOf(double world) => (world / kChunkSize).floor();

  /// The group covering chunk column (cx, cz). Arithmetic shift floors for
  /// negative coordinates (kGroupSize is 2).
  static GroupPos _groupOfColumn(int cx, int cz) => (x: cx >> 1, z: cz >> 1);

  static GroupPos _groupOfChunk(ChunkPos pos) => _groupOfColumn(pos.x, pos.z);

  /// Whether the whole group is loaded. Groups load and unload atomically, so
  /// one member chunk stands in for all of them.
  bool _groupLoaded(GroupPos pos) =>
      world.isLoaded(ChunkPos(pos.x * kGroupSize, 0, pos.z * kGroupSize));

  /// Squared distance from column (cx, cz) to the nearest member column of
  /// [pos].
  static int _groupDistSq(GroupPos pos, int cx, int cz) {
    var best = 1 << 30;
    for (var dz = 0; dz < kGroupSize; dz++) {
      for (var dx = 0; dx < kGroupSize; dx++) {
        final ddx = pos.x * kGroupSize + dx - cx;
        final ddz = pos.z * kGroupSize + dz - cz;
        final d = ddx * ddx + ddz * ddz;
        if (d < best) best = d;
      }
    }
    return best;
  }

  /// Synchronously generates and meshes a small radius of groups around the
  /// spawn so there is ground on the first frame, then queues the render
  /// radius to stream in.
  void streamInitial(vm.Vector3 playerPos) {
    final cx = columnOf(playerPos.x);
    final cz = columnOf(playerPos.z);
    final center = _groupOfColumn(cx, cz);
    for (var dz = -_kInitialGroupRadius; dz <= _kInitialGroupRadius; dz++) {
      for (var dx = -_kInitialGroupRadius; dx <= _kInitialGroupRadius; dx++) {
        _generateGroupSync((x: center.x + dx, z: center.z + dz));
      }
    }
    for (var dz = -_kInitialGroupRadius; dz <= _kInitialGroupRadius; dz++) {
      for (var dx = -_kInitialGroupRadius; dx <= _kInitialGroupRadius; dx++) {
        _meshSync((x: center.x + dx, z: center.z + dz));
      }
    }
    _colX = cx;
    _colZ = cz;
    _enqueueAround(cx, cz);
  }

  void _generateGroupSync(GroupPos pos) {
    _loadedGroupSet.add(pos);
    for (var dz = 0; dz < kGroupSize; dz++) {
      for (var dx = 0; dx < kGroupSize; dx++) {
        final cx = pos.x * kGroupSize + dx;
        final cz = pos.z * kGroupSize + dz;
        final chunks = world.generator.generateStack(cx, cz, kChunkStackY);
        for (var cy = 0; cy < kChunkStackY; cy++) {
          world.insertChunk(ChunkPos(cx, cy, cz), chunks[cy]);
        }
      }
    }
  }

  /// Per-frame: update load/unload as the player crosses columns, submit work to
  /// the pool, then apply completed results within budget.
  void update(vm.Vector3 playerPos) {
    _frame++;
    final cx = columnOf(playerPos.x);
    final cz = columnOf(playerPos.z);
    if (cx != _colX || cz != _colZ) {
      _colX = cx;
      _colZ = cz;
      _unloadFar(cx, cz);
      _enqueueAround(cx, cz);
    }
    if (_frame % _kReconcileInterval == 0) _reconcile();
    _submitWork();
    _pool.pump(_kWebPumpBudget);
    _drainResults();
  }

  /// Recovers groups that streaming lost track of, so a dropped worker result
  /// (a worker exception, an isolate teardown) cannot strand a group forever.
  /// Drops jobs that have been pending too long (presumed lost) so they can
  /// resubmit, re-queues in-range groups the queue no longer holds, and
  /// re-dirties any loaded group that never got a mesh applied.
  void _reconcile() {
    final staleBefore = _frame - _kPendingStaleFrames;
    _pendingGen.removeWhere((_, job) => job.frame < staleBefore);
    _pendingMesh.removeWhere((pos, job) {
      if (job.frame >= staleBefore) return false;
      if (_groupLoaded(pos)) _meshDirty.add(pos); // re-mesh on the next pass
      return true;
    });
    // Re-queue any in-range unloaded group that is no longer pending or
    // queued.
    _enqueueAround(_colX!, _colZ!);
    // A loaded group that never had a mesh applied (and isn't already queued
    // to) had its mesh result lost; re-dirty it. Groups meshed to empty are
    // in [_meshed], so they are not needlessly re-meshed.
    for (final pos in _loadedGroupSet) {
      if (!_meshed.contains(pos) &&
          !_meshDirty.contains(pos) &&
          !_pendingMesh.containsKey(pos)) {
        _meshDirty.add(pos);
      }
    }
  }

  /// Rebuilds the load queue: every not-yet-loaded group with a member column
  /// within the render radius of column (cx, cz), nearest first.
  void _enqueueAround(int cx, int cz) {
    _loadQueue.clear();
    final r = _renderRadius;
    final rSq = r * r;
    final g0x = (cx - r) >> 1, g1x = (cx + r) >> 1;
    final g0z = (cz - r) >> 1, g1z = (cz + r) >> 1;
    for (var gz = g0z; gz <= g1z; gz++) {
      for (var gx = g0x; gx <= g1x; gx++) {
        final pos = (x: gx, z: gz);
        if (_groupDistSq(pos, cx, cz) > rSq) continue; // circular radius
        if (!_groupLoaded(pos)) _loadQueue.add(pos);
      }
    }
    _loadQueue.sort(
      (a, b) => _groupDistSq(a, cx, cz) - _groupDistSq(b, cx, cz),
    );
  }

  /// Drops groups past the unload radius (their chunks, node, and any
  /// queued/pending work), re-meshing the neighbor groups that remain so they
  /// re-expose boundary faces.
  void _unloadFar(int cx, int cz) {
    final u = _unloadRadius;
    final toUnload = <GroupPos>[];
    for (final pos in _loadedGroupSet) {
      if (_groupDistSq(pos, cx, cz) > u * u) toUnload.add(pos);
    }
    for (final pos in toUnload) {
      _removeNode(pos);
      _loadedGroupSet.remove(pos);
      _meshed.remove(pos);
      _meshDirty.remove(pos);
      _pendingGen.remove(
        pos,
      ); // stale gen/mesh results now discarded on arrival
      _pendingMesh.remove(pos);
      for (var dz = 0; dz < kGroupSize; dz++) {
        for (var dx = 0; dx < kGroupSize; dx++) {
          for (var cy = 0; cy < kChunkStackY; cy++) {
            world.unloadChunk(
              ChunkPos(pos.x * kGroupSize + dx, cy, pos.z * kGroupSize + dz),
            );
          }
        }
      }
      _markNeighborsDirty(pos);
    }
    // Any queued (not yet started) job for an unloaded group is pointless.
    _pool.discardQueued((job) => !_groupLoaded((x: job.pos.x, z: job.pos.z)));
  }

  void _markNeighborsDirty(GroupPos pos) {
    for (final n in _fourNeighbors(pos)) {
      if (_groupLoaded(n)) _meshDirty.add(n);
    }
  }

  static Iterable<GroupPos> _fourNeighbors(GroupPos p) => [
    (x: p.x - 1, z: p.z),
    (x: p.x + 1, z: p.z),
    (x: p.x, z: p.z - 1),
    (x: p.x, z: p.z + 1),
  ];

  /// Fills the pool up to the in-flight cap, meshing dirty groups first (they
  /// produce visible geometry) then generating queued groups (which feed
  /// future meshes). This self-balances: early on the dirty set is empty so
  /// capacity goes to generation, and as groups generate the dirty set drives
  /// meshing.
  void _submitWork() {
    var capacity = _kMaxInFlight - _pool.inFlight;
    if (capacity > _kMaxSubmitsPerFrame) capacity = _kMaxSubmitsPerFrame;
    if (capacity <= 0) return;

    if (_meshDirty.isNotEmpty) {
      for (final pos in _meshDirty.toList()) {
        if (capacity <= 0) break;
        _meshDirty.remove(pos);
        if (!_groupLoaded(pos)) continue; // unloaded since being marked
        final id = ++_jobId;
        _pendingMesh[pos] = (id: id, frame: _frame);
        _pool.submit(_meshGroupJob(id, pos));
        capacity--;
      }
    }

    while (_loadQueue.isNotEmpty && capacity > 0) {
      final pos = _loadQueue.removeAt(0);
      if (_groupLoaded(pos) || _pendingGen.containsKey(pos)) continue;
      final id = ++_jobId;
      _pendingGen[pos] = (id: id, frame: _frame);
      _pool.submit(
        GenerateGroupJob(id, ChunkPos(pos.x, 0, pos.z), seed, kChunkStackY),
      );
      capacity--;
    }
  }

  List<Uint16List?>? _columnBlocks(int cx, int cz) {
    if (!world.isLoaded(ChunkPos(cx, 0, cz))) return null;
    return [
      for (var cy = 0; cy < kChunkStackY; cy++)
        world.chunkAt(ChunkPos(cx, cy, cz))?.blocks,
    ];
  }

  MeshGroupJob _meshGroupJob(int id, GroupPos pos) {
    final bx = pos.x * kGroupSize, bz = pos.z * kGroupSize;
    return MeshGroupJob(
      id,
      ChunkPos(pos.x, 0, pos.z),
      [
        for (var dz = 0; dz < kGroupSize; dz++)
          for (var dx = 0; dx < kGroupSize; dx++)
            _columnBlocks(bx + dx, bz + dz),
      ],
      negX: [
        for (var dz = 0; dz < kGroupSize; dz++) _columnBlocks(bx - 1, bz + dz),
      ],
      posX: [
        for (var dz = 0; dz < kGroupSize; dz++)
          _columnBlocks(bx + kGroupSize, bz + dz),
      ],
      negZ: [
        for (var dx = 0; dx < kGroupSize; dx++) _columnBlocks(bx + dx, bz - 1),
      ],
      posZ: [
        for (var dx = 0; dx < kGroupSize; dx++)
          _columnBlocks(bx + dx, bz + kGroupSize),
      ],
    );
  }

  /// Applies completed jobs: generate results (cheap, all applied) populate the
  /// world and dirty their neighborhood; mesh results (node build, budgeted)
  /// become group nodes.
  void _drainResults() {
    while (_pool.results.isNotEmpty) {
      final result = _pool.results.removeFirst();
      final pos = (x: result.pos.x, z: result.pos.z);
      switch (result) {
        case GenerateGroupResult():
          _applyGenerate(pos, result);
        case MeshGroupResult():
          _readyMeshes.add(result);
        case FailedResult():
          // A job threw; clear its pending entry (if still current) so the
          // reconcile/enqueue re-drives the group instead of stranding it.
          if (_pendingGen[pos]?.id == result.id) {
            _pendingGen.remove(pos);
          }
          if (_pendingMesh[pos]?.id == result.id) {
            _pendingMesh.remove(pos);
          }
      }
    }
    final stopwatch = Stopwatch()..start();
    var applied = 0;
    while (_readyMeshes.isNotEmpty) {
      if (_applyMesh(_readyMeshes.removeFirst())) applied++;
      if (applied >= 1 && stopwatch.elapsedMicroseconds > _kApplyBudgetMicros) {
        break;
      }
    }
  }

  void _applyGenerate(GroupPos pos, GenerateGroupResult result) {
    // Stale result (the group was unloaded, reissued, or presumed lost).
    if (_pendingGen[pos]?.id != result.id) return;
    _pendingGen.remove(pos);
    _loadedGroupSet.add(pos);
    for (var dz = 0; dz < kGroupSize; dz++) {
      for (var dx = 0; dx < kGroupSize; dx++) {
        final blocks = result.columns[dz * kGroupSize + dx];
        for (var cy = 0; cy < blocks.length; cy++) {
          world.insertChunk(
            ChunkPos(pos.x * kGroupSize + dx, cy, pos.z * kGroupSize + dz),
            Chunk.fromBlocks(blocks[cy]),
          );
        }
      }
    }
    _meshDirty.add(pos);
    _markNeighborsDirty(pos);
  }

  /// Returns whether a node was built (a stale/empty result counts as no work,
  /// so it does not consume the frame's node-build budget).
  bool _applyMesh(MeshGroupResult result) {
    final pos = (x: result.pos.x, z: result.pos.z);
    if (_pendingMesh[pos]?.id != result.id) return false; // stale
    _pendingMesh.remove(pos);
    if (!_groupLoaded(pos)) return false;
    _installNode(pos, result.mesh);
    return true;
  }

  /// Synchronously meshes and installs group [pos] on the main isolate (spawn
  /// ring and edits). Cancels any in-flight async mesh for it so a late result
  /// cannot overwrite the fresh geometry.
  void _meshSync(GroupPos pos) {
    if (!_groupLoaded(pos)) return;
    // Drop any in-flight async mesh for pos: with no pending entry, a late
    // result finds no id match and is discarded, so it cannot overwrite this
    // fresh geometry. _installNode marks pos meshed.
    _pendingMesh.remove(pos);
    _meshDirty.remove(pos);
    final bx = pos.x * kGroupSize, bz = pos.z * kGroupSize;
    List<Chunk?>? column(int cx, int cz) {
      if (!world.isLoaded(ChunkPos(cx, 0, cz))) return null;
      return [
        for (var cy = 0; cy < kChunkStackY; cy++)
          world.chunkAt(ChunkPos(cx, cy, cz)),
      ];
    }

    _installNode(
      pos,
      buildGroupMesh(
        [
          for (var dz = 0; dz < kGroupSize; dz++)
            for (var dx = 0; dx < kGroupSize; dx++) column(bx + dx, bz + dz),
        ],
        negX: [for (var dz = 0; dz < kGroupSize; dz++) column(bx - 1, bz + dz)],
        posX: [
          for (var dz = 0; dz < kGroupSize; dz++)
            column(bx + kGroupSize, bz + dz),
        ],
        negZ: [for (var dx = 0; dx < kGroupSize; dx++) column(bx + dx, bz - 1)],
        posZ: [
          for (var dx = 0; dx < kGroupSize; dx++)
            column(bx + dx, bz + kGroupSize),
        ],
      ),
    );
  }

  /// Re-meshes the groups covering the given chunks after an edit. The first
  /// position's group (the edited one) rebuilds synchronously for immediate
  /// feedback; the neighbor groups a border edit exposes rebuild through the
  /// worker within a frame or two.
  void remeshNow(Iterable<ChunkPos> positions) {
    GroupPos? edited;
    final rest = <GroupPos>{};
    for (final pos in positions) {
      final group = _groupOfChunk(pos);
      if (edited == null) {
        edited = group;
      } else if (group != edited) {
        rest.add(group);
      }
    }
    if (edited == null) return;
    _meshSync(edited);
    for (final group in rest) {
      if (_groupLoaded(group)) _meshDirty.add(group);
    }
  }

  void _installNode(GroupPos pos, ChunkMesh mesh) {
    _removeNode(pos);
    _meshed.add(pos); // has a current mesh now (even if it is empty)
    if (mesh.isEmpty) return;
    final node = buildChunkNode(
      mesh,
      origin: _origin(pos),
      atlas: _atlas,
      waterMaterial: _waterMaterial,
    );
    _nodes[pos] = node;
    _nodeTris[pos] = mesh.triangleCount;
    scene.add(node);
  }

  void _removeNode(GroupPos pos) {
    final node = _nodes.remove(pos);
    if (node != null) scene.remove(node);
    _nodeTris.remove(pos);
  }

  void dispose() => _pool.dispose();
}
