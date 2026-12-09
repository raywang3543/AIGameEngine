import 'protocol.dart';
import 'signaling/messages.dart';
import 'simulation.dart';

typedef GuestConnection = ({String memberId, int generation});

final class GuestSlot {
  GuestSlot(this.index, this.memberId);
  final int index;
  final String memberId;
  final recoveryKey = newCredential();
  int? generation;
  int lastGeneration = 0;
  int? reserveUntil;
  final inputs = <int, NetInputFrame>{};
  int lastReceived = 0, acknowledged = 0;
  NetInput sustained = NetInput.neutral;
}

final class AuthorityStep<S> {
  AuthorityStep(this.tick, List<NetInput> inputs, this.state, this.digest)
    : inputs = List.unmodifiable(inputs);

  final int tick;
  final List<NetInput> inputs;
  final S state;
  final String digest;
}

final class HostRoom<S> {
  HostRoom(this.spec, this.simulation, this.codec, this.reconnectGrace)
    : _slots = List.filled(spec.maxPlayers, null) {
    _slots[0] = GuestSlot(0, '')..generation = 1;
    state = simulation.save();
    digest = codec.digest(state);
  }

  final RoomSpec spec;
  final NetSimulation<S> simulation;
  final SnapshotCodec<S> codec;
  final Duration reconnectGrace;
  final List<GuestSlot?> _slots;
  int tick = 0;
  late S state;
  late String digest;

  GuestSlot? slotFor(String memberId) => _slots
      .whereType<GuestSlot>()
      .where((slot) => slot.memberId == memberId)
      .firstOrNull;

  GuestSlot attach(GuestConnection peer, String? recovery, int now) {
    final previous = slotFor(peer.memberId);
    if (previous != null) {
      if (previous.recoveryKey != recovery ||
          peer.generation <= previous.lastGeneration ||
          (previous.reserveUntil != null && now >= previous.reserveUntil!)) {
        throw const FormatException('Invalid or expired recovery credential');
      }
      previous
        ..generation = peer.generation
        ..lastGeneration = peer.generation
        ..reserveUntil = null
        ..inputs.clear()
        ..sustained = NetInput.neutral;
      return previous;
    }
    if (recovery != null) throw const FormatException('Recovery slot expired');
    final index = _slots.indexOf(null);
    if (index < 0) throw const FormatException('Room is full');
    return _slots[index] = GuestSlot(index, peer.memberId)
      ..generation = peer.generation
      ..lastGeneration = peer.generation;
  }

  void disconnect(GuestConnection peer, int now, {bool leave = false}) {
    final slot = slotFor(peer.memberId);
    if (slot == null || slot.generation != peer.generation) return;
    if (leave) {
      _slots[slot.index] = null;
      return;
    }
    _slots[slot.index]!
      ..reserveUntil = now + reconnectGrace.inMicroseconds
      ..generation = null
      ..inputs.clear()
      ..sustained = NetInput.neutral;
  }

  void releaseMember(String memberId) {
    final slot = slotFor(memberId);
    if (slot != null) _slots[slot.index] = null;
  }

  List<String> expire(int now) {
    final expired = <String>[];
    for (var index = 1; index < _slots.length; index++) {
      final slot = _slots[index];
      final deadline = slot?.reserveUntil;
      if (slot != null && deadline != null && now >= deadline) {
        expired.add(slot.memberId);
        _slots[index] = null;
      }
    }
    return expired;
  }

  bool accept(GuestSlot slot, NetInputFrame frame) {
    if (slot.generation == null ||
        frame.sequence <= slot.lastReceived ||
        frame.tick <= tick ||
        frame.tick > tick + spec.ticks.predictionWindow ||
        slot.inputs.containsKey(frame.tick)) {
      return false;
    }
    slot.lastReceived = frame.sequence;
    slot.inputs[frame.tick] = frame;
    return true;
  }

  void addLocal(NetInput input, int sequence) =>
      accept(_slots[0]!, NetInputFrame(tick + 1, sequence, input));

  void neutralize(GuestSlot slot) {
    slot.inputs.clear();
    slot.sustained = NetInput.neutral;
  }

  AuthorityStep<S> step() {
    tick++;
    final inputs = <NetInput>[];
    for (final slot in _slots) {
      final frame = slot?.inputs.remove(tick);
      if (slot != null && frame != null) {
        slot.acknowledged = frame.sequence;
        slot.sustained = frame.input.sustained();
      }
      inputs.add(frame?.input ?? slot?.sustained ?? NetInput.neutral);
    }
    simulation.step(tick, List.unmodifiable(inputs));
    state = simulation.save();
    digest = codec.digest(state);
    return AuthorityStep(tick, inputs, state, digest);
  }

  JsonObject snapshot(GuestSlot slot, {bool checkpoint = false}) => {
    'tick': tick,
    'state': codec.encode(state),
    'digest': digest,
    'ack': slot.acknowledged,
    if (checkpoint)
      'inputs': [
        for (final current in _slots)
          (current?.sustained ?? NetInput.neutral).toJson(),
      ],
  };
}
