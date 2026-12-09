import 'dart:collection';
import 'dart:math' as math;

import 'protocol.dart';
import 'simulation.dart';

final class StateSync<S> {
  StateSync(this.simulation, this.spec, this.slot);

  final NetSimulation<S> simulation;
  final RoomSpec spec;
  final int slot;
  final _pending = Queue<NetInputFrame>();
  final _snapshots = Queue<({int tick, S state})>();
  late S local;
  int confirmedTick = 0, confirmedSequence = 0, _localTick = 0;
  int receivedAt = 0, replayedInputs = 0;
  double _presentationTick = 0;
  String digest = '';
  int get pendingInputs => _pending.length;

  void restore(int tick, int ack, S state, String digest, int now) {
    _snapshots.clear();
    _pending.clear();
    _presentationTick = tick.toDouble();
    _apply(tick, ack, state, digest, now);
  }

  bool schedule(NetInputFrame input) {
    if (_pending.length >= spec.ticks.predictionWindow) return false;
    _pending.addLast(input);
    _predict(input.input);
    return true;
  }

  void clearLocal() {
    _pending.clear();
    final baseline = _snapshots.last;
    simulation.restore(baseline.state);
    local = baseline.state;
    _localTick = baseline.tick;
  }

  bool apply(int tick, int ack, S state, String digest, int now) {
    if (tick <= confirmedTick || ack < confirmedSequence) return false;
    _apply(tick, ack, state, digest, now);
    return true;
  }

  void _apply(int tick, int ack, S state, String digest, int now) {
    confirmedTick = _localTick = tick;
    confirmedSequence = ack;
    receivedAt = now;
    this.digest = digest;
    _snapshots.addLast((tick: tick, state: state));
    while (_snapshots.length > 1 &&
        _snapshots.first.tick < tick - spec.ticks.history) {
      _snapshots.removeFirst();
    }

    _pending.removeWhere((frame) => frame.sequence <= ack);
    simulation.restore(state);
    local = state;
    replayedInputs = _pending.length;
    for (final frame in _pending) {
      _predict(frame.input);
    }
  }

  void _predict(NetInput input) {
    simulation.step(
      ++_localTick,
      List.unmodifiable([
        for (var index = 0; index < spec.maxPlayers; index++)
          index == slot ? input : NetInput.neutral,
      ]),
    );
    local = simulation.save();
  }

  NetPresentation<S> sample(int now) {
    final latest = _snapshots.last;
    final elapsedTicks =
        (now - receivedAt) * spec.tickRate / Duration.microsecondsPerSecond;
    _presentationTick = math.max(
      _presentationTick,
      math.min(
        latest.tick.toDouble(),
        latest.tick - spec.ticks.interpolationDelay + elapsedTicks,
      ),
    );
    var older = _snapshots.first;
    var newer = older;
    for (final snapshot in _snapshots) {
      newer = snapshot;
      if (snapshot.tick >= _presentationTick) break;
      older = snapshot;
    }
    final alpha = older.tick == newer.tick
        ? 0.0
        : ((_presentationTick - older.tick) / (newer.tick - older.tick)).clamp(
            0.0,
            1.0,
          );
    return NetPresentation(
      local: local,
      older: older.state,
      newer: newer.state,
      olderTick: older.tick,
      newerTick: newer.tick,
      alpha: alpha,
    );
  }
}
