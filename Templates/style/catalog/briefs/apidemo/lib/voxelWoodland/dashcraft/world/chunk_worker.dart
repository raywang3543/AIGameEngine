import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../voxel/chunk.dart';
import '../voxel/mesher.dart';
import 'chunk_pos.dart';
import 'terrain_generator.dart';
// Picks the isolate-backed pool on native and the inline pool on web (which has
// no isolates). Both expose `createChunkWorkerPool()`.
import 'chunk_worker_native.dart'
    if (dart.library.js_interop) 'chunk_worker_web.dart';

/// A unit of pure CPU work handed to a worker: either generate a chunk's block
/// data from the seed, or mesh block data into vertex/index arrays. Both are
/// isolate-safe (plain data in, plain data out, no GPU handles), so they run on
/// a worker isolate on native and inline on web.
sealed class ChunkJob {
  const ChunkJob(this.id, this.pos);

  /// Monotonic id so a result can be matched back to its request (and stale
  /// results for an unloaded chunk discarded).
  final int id;
  final ChunkPos pos;
}

/// Generate the block data for a whole [kGroupSize] x [kGroupSize] group of
/// chunk columns, each a vertical stack of [stackY] chunks, from [seed].
/// [pos] carries the group coordinate in x/z ([pos.y] is 0). Grouping keeps
/// the per-column terrain work running once per column while producing the
/// render-node-sized unit in one round trip.
class GenerateGroupJob extends ChunkJob {
  const GenerateGroupJob(super.id, super.pos, this.seed, this.stackY);

  final int seed;
  final int stackY;
}

/// Mesh a group's chunk [columns] (indexed `dz * kGroupSize + dx`, each a
/// stack of raw `Chunk.blocks` arrays, null for an empty chunk) into one
/// merged per-layer geometry, culling the group's outer faces against the
/// neighbor groups' facing column stacks ([negX]/[posX] indexed by dz,
/// [negZ]/[posZ] indexed by dx; null at the edge of the loaded world).
class MeshGroupJob extends ChunkJob {
  const MeshGroupJob(
    super.id,
    super.pos,
    this.columns, {
    this.negX,
    this.posX,
    this.negZ,
    this.posZ,
  });

  final List<List<Uint16List?>?> columns;
  final List<List<Uint16List?>?>? negX;
  final List<List<Uint16List?>?>? posX;
  final List<List<Uint16List?>?>? negZ;
  final List<List<Uint16List?>?>? posZ;
}

/// The result of a [ChunkJob], carrying its [id]/[pos] back so the streamer can
/// match it and drop stale work.
sealed class ChunkResult {
  const ChunkResult(this.id, this.pos);

  final int id;
  final ChunkPos pos;
}

class GenerateGroupResult extends ChunkResult {
  const GenerateGroupResult(super.id, super.pos, this.columns);

  /// Per member column (indexed `dz * kGroupSize + dx`), the stack's block
  /// arrays (index = chunk y).
  final List<List<Uint16List>> columns;
}

class MeshGroupResult extends ChunkResult {
  const MeshGroupResult(super.id, super.pos, this.mesh);

  final ChunkMesh mesh;
}

/// A job that threw. Still returned (never swallowed) so the pool frees the
/// in-flight slot and the streamer re-drives the chunk instead of stranding it.
class FailedResult extends ChunkResult {
  const FailedResult(super.id, super.pos);
}

/// Runs a job to its result. Pure and self-contained so it executes identically
/// on a worker isolate and on the web main isolate. Never throws: a failure
/// comes back as a [FailedResult] so a single bad job cannot kill the worker
/// loop / inline pump or leak an in-flight slot.
ChunkResult runChunkJob(ChunkJob job) {
  try {
    switch (job) {
      case GenerateGroupJob():
        final generator = TerrainGenerator(seed: job.seed);
        final columns = <List<Uint16List>>[];
        for (var dz = 0; dz < kGroupSize; dz++) {
          for (var dx = 0; dx < kGroupSize; dx++) {
            final chunks = generator.generateStack(
              job.pos.x * kGroupSize + dx,
              job.pos.z * kGroupSize + dz,
              job.stackY,
            );
            columns.add([for (final chunk in chunks) chunk.blocks]);
          }
        }
        return GenerateGroupResult(job.id, job.pos, columns);
      case MeshGroupJob():
        return MeshGroupResult(
          job.id,
          job.pos,
          buildGroupMesh(
            _stacksOrNull(job.columns)!,
            negX: _stacksOrNull(job.negX),
            posX: _stacksOrNull(job.posX),
            negZ: _stacksOrNull(job.negZ),
            posZ: _stacksOrNull(job.posZ),
          ),
        );
    }
  } catch (error, stack) {
    debugPrint('Chunk job failed at ${job.pos}: $error\n$stack');
    return FailedResult(job.id, job.pos);
  }
}

List<List<Chunk?>?>? _stacksOrNull(List<List<Uint16List?>?>? stacks) =>
    stacks == null ? null : [for (final stack in stacks) _stackOrNull(stack)];

List<Chunk?>? _stackOrNull(List<Uint16List?>? stack) => stack == null
    ? null
    : [
        for (final blocks in stack)
          blocks == null ? null : Chunk.fromBlocks(blocks),
      ];

/// A pool of background workers that generate and mesh chunks off the main
/// isolate. Submit jobs with [submit]; completed results collect in [results]
/// for the caller to drain each frame (so main-isolate GPU work stays budgeted).
///
/// On native this spawns worker isolates. On web (no isolate support) it runs a
/// budgeted number of jobs inline per [pump], so the same code path and the same
/// budgeted apply hold on both, just without parallelism.
abstract class ChunkWorkerPool {
  factory ChunkWorkerPool() => createChunkWorkerPool();

  /// Results ready for the main isolate to apply, oldest first.
  Queue<ChunkResult> get results;

  /// Number of submitted jobs that have not yet produced a result. The streamer
  /// caps outstanding work against this so a fast flight does not pile up an
  /// unbounded backlog.
  int get inFlight;

  Future<void> start();

  /// Queues [job] for a worker (native) or for inline execution on the next
  /// [pump] (web).
  void submit(ChunkJob job);

  /// Advances web inline execution ([budget] jobs) and dispatches queued work to
  /// idle workers (native). Call once per frame. Drain [results] separately.
  void pump(int budget);

  /// Drops any queued (not yet started) jobs matching [discard]; already-running
  /// or completed jobs are filtered by the streamer via their id instead.
  void discardQueued(bool Function(ChunkJob job) discard);

  void dispose();
}

/// Pool for platforms without isolates (web): jobs run inline on [pump],
/// budgeted so a frame never processes the whole backlog at once. Also used as
/// the native fallback shape and by tests.
class InlineWorkerPool implements ChunkWorkerPool {
  final Queue<ChunkJob> _queue = Queue();
  @override
  final Queue<ChunkResult> results = Queue();

  @override
  int get inFlight => _queue.length;

  @override
  Future<void> start() async {}

  @override
  void submit(ChunkJob job) => _queue.add(job);

  @override
  void pump(int budget) {
    var done = 0;
    while (_queue.isNotEmpty && done < budget) {
      results.add(runChunkJob(_queue.removeFirst()));
      done++;
    }
  }

  @override
  void discardQueued(bool Function(ChunkJob job) discard) {
    final kept = _queue.where((j) => !discard(j)).toList();
    _queue
      ..clear()
      ..addAll(kept);
  }

  @override
  void dispose() {
    _queue.clear();
    results.clear();
  }
}
