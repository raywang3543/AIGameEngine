import 'dart:math' as math;

import 'protocol.dart';
import 'simulation.dart';

typedef FrameResult = ({int? recoveryTick, List<String> committedEvents});

final class FrameSync<S> {
  FrameSync(this.simulation, this.codec, this.spec, this.slot);

  final NetSimulation<S> simulation;
  final SnapshotCodec<S> codec;
  final RoomSpec spec;
  final int slot;
  final _local = <int, NetInput>{};
  final _history = <int, _Frame<S>>{};
  late _Frame<S> _confirmed;
  int confirmedTick = 0, predictedTick = 0;
  int rollbackCount = 0;
  int? lastRollbackTick, lastDesyncTick;
  bool recovering = false;

  S get state => _history[predictedTick]?.state ?? _confirmed.state;
  String get digest => _confirmed.digest;

  void restore(int tick, S state, String digest, List<NetInput> sustained) {
    simulation.restore(state);
    _history.clear();
    _local.removeWhere((key, _) => key <= tick);
    _confirmed = _Frame(state, List.unmodifiable(sustained), digest, const []);
    confirmedTick = predictedTick = tick;
    recovering = false;
  }

  void schedule(NetInputFrame frame) => _local[frame.tick] = frame.input;
  void clearLocal() => _local.clear();

  void predict(int target) {
    if (recovering) return;
    target = math.min(target, confirmedTick + spec.ticks.predictionWindow);
    while (predictedTick < target) {
      final previous = _history[predictedTick] ?? _confirmed;
      final tick = ++predictedTick;
      final inputs = [for (final input in previous.inputs) input.sustained()];
      inputs[slot] = _local[tick] ?? inputs[slot];
      _history[tick] = _step(tick, inputs);
    }
  }

  FrameResult confirm(int tick, List<NetInput> inputs, String expectedDigest) {
    if (recovering || tick <= confirmedTick) {
      return (recoveryTick: null, committedEvents: const []);
    }
    if (tick != confirmedTick + 1) return _desync(confirmedTick + 1);

    final previousPrediction = predictedTick;
    final predicted = _history[tick];
    late _Frame<S> next;
    if (predicted != null && _sameInputs(predicted.inputs, inputs)) {
      next = predicted;
    } else {
      if (tick <= predictedTick) {
        rollbackCount++;
        lastRollbackTick = tick;
      }
      simulation.restore(_confirmed.state);
      _history.clear();
      predictedTick = tick;
      next = _step(tick, inputs);
    }
    if (next.digest != expectedDigest) return _desync(tick);

    _confirmed = next;
    confirmedTick = tick;
    _history.remove(tick);
    _local.removeWhere((key, _) => key <= tick);
    predict(previousPrediction);
    return (recoveryTick: null, committedEvents: next.events);
  }

  FrameResult _desync(int tick) {
    lastDesyncTick = tick;
    recovering = true;
    _history.clear();
    predictedTick = confirmedTick;
    simulation.restore(_confirmed.state);
    return (recoveryTick: tick, committedEvents: const []);
  }

  _Frame<S> _step(int tick, List<NetInput> inputs) {
    final immutable = List<NetInput>.unmodifiable(inputs);
    simulation.step(tick, immutable);
    final state = simulation.save();
    final source = simulation;
    return _Frame(
      state,
      immutable,
      codec.digest(state),
      readStepEvents(source),
    );
  }

  bool _sameInputs(List<NetInput> a, List<NetInput> b) =>
      a.length == b.length &&
      Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);
}

List<String> readStepEvents(Object? simulation) => simulation is NetEventSource
    ? List.unmodifiable(simulation.stepEventIds)
    : const [];

final class _Frame<S> {
  _Frame(this.state, this.inputs, this.digest, this.events);
  final S state;
  final List<NetInput> inputs;
  final String digest;
  final List<String> events;
}
