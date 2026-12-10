import 'chunk_worker.dart';

/// Builds the web worker pool. Web has no isolate support, so this is the
/// inline pool that runs budgeted jobs on the main isolate. Selected by the
/// conditional import in `chunk_worker.dart`.
ChunkWorkerPool createChunkWorkerPool() => InlineWorkerPool();
