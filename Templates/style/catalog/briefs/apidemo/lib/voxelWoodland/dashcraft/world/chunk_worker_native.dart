import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:isolate';

import 'chunk_worker.dart';

/// Builds the native worker pool (isolate-backed). Selected by the conditional
/// import in `chunk_worker.dart`.
ChunkWorkerPool createChunkWorkerPool() => _IsolateWorkerPool();

/// Native pool backed by long-lived isolates. Each worker loops receiving jobs
/// on a port and sending results back; the pool round-robins queued jobs onto
/// idle workers.
class _IsolateWorkerPool implements ChunkWorkerPool {
  _IsolateWorkerPool() : workerCount = _defaultWorkerCount();

  final int workerCount;
  final List<_Worker> _workers = [];
  final Queue<ChunkJob> _queue = Queue();
  @override
  final Queue<ChunkResult> results = Queue();

  int _inFlight = 0;
  @override
  int get inFlight => _inFlight;

  static int _defaultWorkerCount() {
    final n = Platform.numberOfProcessors - 2;
    return n < 1 ? 1 : n;
  }

  @override
  Future<void> start() async {
    for (var i = 0; i < workerCount; i++) {
      _workers.add(await _Worker.spawn(_onResult));
    }
  }

  void _onResult(ChunkResult result) {
    _inFlight--;
    results.add(result);
    _dispatch();
  }

  @override
  void submit(ChunkJob job) {
    _queue.add(job);
    _inFlight++;
    _dispatch();
  }

  @override
  void pump(int budget) => _dispatch();

  void _dispatch() {
    for (final worker in _workers) {
      if (_queue.isEmpty) return;
      if (worker.busy) continue;
      worker.run(_queue.removeFirst());
    }
  }

  @override
  void discardQueued(bool Function(ChunkJob job) discard) {
    final kept = _queue.where((j) => !discard(j)).toList();
    _inFlight -= _queue.length - kept.length;
    _queue
      ..clear()
      ..addAll(kept);
  }

  @override
  void dispose() {
    for (final worker in _workers) {
      worker.dispose();
    }
    _workers.clear();
    _queue.clear();
    results.clear();
  }
}

/// One worker isolate plus the port to feed it. Busy between [run] and the
/// matching result callback.
class _Worker {
  _Worker._(this._sendPort, this._receivePort);

  final SendPort _sendPort;
  final ReceivePort _receivePort;
  bool busy = false;

  static Future<_Worker> spawn(void Function(ChunkResult) onResult) async {
    final receivePort = ReceivePort();
    final ready = Completer<SendPort>();
    late final _Worker worker;
    receivePort.listen((message) {
      if (message is SendPort) {
        ready.complete(message);
      } else if (message is ChunkResult) {
        worker.busy = false;
        onResult(message);
      }
    });
    await Isolate.spawn(_workerEntry, receivePort.sendPort);
    final sendPort = await ready.future;
    worker = _Worker._(sendPort, receivePort);
    return worker;
  }

  void run(ChunkJob job) {
    busy = true;
    _sendPort.send(job);
  }

  void dispose() {
    _sendPort.send(_kShutdown);
    _receivePort.close();
  }
}

/// Sentinel telling a worker to exit its loop.
const String _kShutdown = '__shutdown__';

/// Worker isolate entry point: hand a fresh receive port back to the pool, then
/// run each job and reply with its result until told to shut down.
void _workerEntry(SendPort toPool) {
  final port = ReceivePort();
  toPool.send(port.sendPort);
  port.listen((message) {
    if (message == _kShutdown) {
      port.close();
      return;
    }
    toPool.send(runChunkJob(message as ChunkJob));
  });
}
