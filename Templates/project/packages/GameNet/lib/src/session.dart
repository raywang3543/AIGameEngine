import 'dart:async';
import 'dart:math' as math;

import 'frame_sync.dart';
import 'host_room.dart';
import 'protocol.dart';
import 'signaling/client.dart';
import 'signaling/messages.dart';
import 'simulation.dart';
import 'state_sync.dart';
import 'tick_clock.dart';
import 'transport.dart';

enum NetStatus {
  idle,
  creating,
  joining,
  connecting,
  active,
  reconnecting,
  ended,
  failed,
  closed,
}

typedef NetConfirmation = ({
  int tick,
  int sequence,
  String digest,
  bool checkpoint,
});

typedef PeerDiagnostics = ({
  String memberId,
  int generation,
  bool open,
  String? localIce,
  String? remoteIce,
});

final class NetStats {
  const NetStats({
    required this.tick,
    required this.confirmedTick,
    required this.confirmedSequence,
    required this.digest,
    required this.peers,
    required this.pendingInputs,
    required this.replayedInputs,
    required this.rollbackCount,
    required this.lastRollbackTick,
    required this.lastDesyncTick,
    required this.lastCheckpointTick,
    required this.snapshotAge,
    required this.droppedClockTicks,
    required this.lastInput,
    required this.lastEventId,
  });

  final int tick,
      confirmedTick,
      confirmedSequence,
      pendingInputs,
      replayedInputs;
  final int rollbackCount, droppedClockTicks;
  final int? lastRollbackTick, lastDesyncTick, lastCheckpointTick;
  final String digest;
  final List<PeerDiagnostics> peers;
  final Duration? snapshotAge;
  final NetInputFrame? lastInput;
  final String? lastEventId;
}

/// Owns one game's lifetime. Create a fresh session for another room.
final class NetSession<S> {
  NetSession({
    required this.gameId,
    required this.simulationVersion,
    this.protocolVersion = 1,
    required this.signaling,
    required this.peers,
    required this.simulation,
    required this.codec,
    this.reconnectGrace = const Duration(seconds: 60),
    this.handshakeTimeout = const Duration(seconds: 12),
    this.heartbeatInterval = const Duration(seconds: 15),
    this.peerTimeout = const Duration(seconds: 8),
  });

  final String gameId;
  final int protocolVersion, simulationVersion;
  final SignalingClient signaling;
  final NetPeerFactory peers;
  final NetSimulation<S> simulation;
  final SnapshotCodec<S> codec;
  final Duration reconnectGrace,
      handshakeTimeout,
      heartbeatInterval,
      peerTimeout;

  final _time = Stopwatch()..start();
  final _input = InputAccumulator();
  final _statusChanges = StreamController<NetStatus>.broadcast();
  final _events = StreamController<String>.broadcast();
  final _confirmations = StreamController<NetConfirmation>.broadcast();
  final _links = <GuestConnection, _Link>{};
  final _eventIds = <String, int>{};
  RoomMembership? _membership;
  NetStatus _status = NetStatus.idle;
  HostRoom<S>? _host;
  FrameSync<S>? _frame;
  StateSync<S>? _state;
  TickClock? _clock;
  Timer? _timer, _heartbeat;
  Future<void>? _closing;
  Future<RoomMembership>? _registering;
  Completer<void>? _firstJoin;
  _Link? _upstream;
  NetInputFrame? _lastInput;
  String? _memberRecoveryKey,
      _error,
      _signalingError,
      _lastEventId,
      _resumeRequestId;
  int? _slot, _recoveryStart, _lastCheckpoint;
  int _nextRecovery = 0,
      _nextCheckpoint = 0,
      _guestTick = 0,
      _sequence = 0,
      _ack = 0;
  bool _paused = false, _stopping = false, _renewing = false;

  NetStatus get status => _status;
  Stream<NetStatus> get statusChanges => _statusChanges.stream;
  Stream<String> get committedEvents => _events.stream;
  Stream<NetConfirmation> get confirmations => _confirmations.stream;
  String? get roomId => _membership?.roomId;
  RoomSpec? get roomSpec => _membership?.spec;
  int? get slot => _slot;
  bool get isHost => _membership?.isHost ?? false;
  String? get error => _error;
  String? get signalingError => _signalingError;
  int get confirmedTick =>
      _host?.tick ?? _frame?.confirmedTick ?? _state?.confirmedTick ?? 0;
  int get _now => _time.elapsedMicroseconds;

  NetStats get stats => NetStats(
    tick: _host?.tick ?? _frame?.predictedTick ?? _guestTick,
    confirmedTick: confirmedTick,
    confirmedSequence: _host != null
        ? _sequence
        : _state?.confirmedSequence ?? _ack,
    digest: _host?.digest ?? _frame?.digest ?? _state?.digest ?? '',
    peers: List.unmodifiable(
      _links.values.map(
        (link) => (
          memberId: link.key.memberId,
          generation: link.key.generation,
          open: link.channel != null,
          localIce: link.localIce,
          remoteIce: link.remoteIce,
        ),
      ),
    ),
    pendingInputs: _state?.pendingInputs ?? 0,
    replayedInputs: _state?.replayedInputs ?? 0,
    rollbackCount: _frame?.rollbackCount ?? 0,
    lastRollbackTick: _frame?.lastRollbackTick,
    lastDesyncTick: _frame?.lastDesyncTick,
    lastCheckpointTick: _lastCheckpoint,
    snapshotAge: _state == null
        ? null
        : Duration(microseconds: _now - _state!.receivedAt),
    droppedClockTicks: _clock?.droppedTicks ?? 0,
    lastInput: _lastInput,
    lastEventId: _lastEventId,
  );

  Future<String> createRoom(RoomSpec spec) async {
    _requireIdle();
    _checkCompatibility(spec);
    _setStatus(NetStatus.creating);
    final requestId = newCredential();
    try {
      final member = await _register(
        () => signaling.createRoom(spec, requestId: requestId),
      );
      if (_stopping) throw StateError('Session closed');
      _membership = member;
      _host = HostRoom(spec, simulation, codec, reconnectGrace);
      _slot = 0;
      _startClock();
      _startPoll(member);
      _heartbeat = Timer.periodic(
        heartbeatInterval,
        (_) => unawaited(_renew()),
      );
      _setStatus(NetStatus.active);
      return member.roomId;
    } catch (error) {
      _finish(NetStatus.failed, error.toString());
      rethrow;
    }
  }

  Future<void> joinRoom(String roomId) async {
    _requireIdle();
    _setStatus(NetStatus.joining);
    final requestId = newCredential();
    try {
      final member = await _register(
        () => signaling.joinRoom(roomId, requestId: requestId),
      );
      if (_stopping) throw StateError('Session closed');
      _membership = member;
      _checkCompatibility(member.spec);
      final first = _firstJoin = Completer<void>();
      _setStatus(NetStatus.connecting);
      _beginGuest(member);
      await first.future;
      if (status != NetStatus.active) {
        throw StateError(_error ?? 'Room closed before the handshake');
      }
    } catch (error) {
      _finish(NetStatus.failed, error.toString());
      rethrow;
    } finally {
      _firstJoin = null;
    }
  }

  Future<RoomMembership> _register(
    Future<RoomMembership> Function() operation,
  ) async {
    Future<RoomMembership> attempt() async {
      try {
        return await operation();
      } on SignalingException catch (error) {
        if (_stopping || !error.transient) rethrow;
        return operation();
      }
    }

    final running = _registering = attempt();
    try {
      return await running;
    } finally {
      if (identical(_registering, running) && !_stopping) _registering = null;
    }
  }

  void submitInput(NetInput input) {
    if (!_paused && status == NetStatus.active) _input.add(input);
  }

  void pauseInput() {
    if (_paused) return;
    _paused = true;
    _discardLocalInput();
    final link = _upstream;
    if (link?.ready ?? false) _send(link!, PacketType.neutral, {});
  }

  void resume() => _paused = false;

  /// Replace the guest connection and recover its slot. A transport failure
  /// runs the same procedure automatically.
  void reconnect() {
    final link = _upstream;
    if (link != null && link.ready && !isHost) {
      _drop(link, 'Reopening peer connection');
    }
  }

  NetPresentation<S>? samplePresentation() {
    final state = _state;
    if (state != null) return state.sample(_now);
    if (_host == null && _frame == null) return null;
    final value = _host != null ? _host!.state : _frame!.state;
    return NetPresentation(
      local: value,
      older: value,
      newer: value,
      olderTick: confirmedTick,
      newerTick: confirmedTick,
      alpha: 0,
    );
  }

  Future<void> close() => _shutdown(NetStatus.closed);

  Future<void> _shutdown(NetStatus terminal) {
    if (_closing case final closing?) return closing;
    _stopping = true;
    _setStatus(terminal);
    _firstJoin?.completeIfPending();
    _timer?.cancel();
    _heartbeat?.cancel();
    _clock = null;
    final closingLinks = _links.values.toList();
    _links.clear();
    _upstream = null;
    _discardLocalInput();
    _host = null;
    _frame = null;
    _state = null;
    _eventIds.clear();
    final completion = Completer<void>();
    _closing = completion.future;
    unawaited(() async {
      try {
        await Future.wait([
          for (final link in closingLinks) _finishLink(link, terminal),
          _unregister(),
        ]);
      } finally {
        signaling.close();
        unawaited(_statusChanges.close());
        unawaited(_events.close());
        unawaited(_confirmations.close());
        completion.complete();
      }
    }());
    return completion.future;
  }

  Future<void> _unregister() async {
    try {
      final registering = _registering;
      var member = _membership;
      if (registering != null) {
        try {
          member = await registering;
        } on Exception {
          // A failed reconnect still has its previous membership to clean up.
        }
      }
      if (member == null) return;
      await (member.isHost
              ? signaling.closeRoom(member)
              : signaling.leaveRoom(member))
          .timeout(const Duration(seconds: 2));
    } on Exception {
      // The lease and host's disconnected-slot deadline handle offline exit.
    }
  }

  Future<void> _finishLink(_Link link, NetStatus terminal) async {
    if (link.ready && terminal == NetStatus.closed) {
      await _sendDirect(
        link,
        isHost ? PacketType.ended : PacketType.leave,
        {},
      ).timeout(const Duration(milliseconds: 500), onTimeout: () => false);
    }
    await _closeLink(link)
        .timeout(const Duration(seconds: 2), onTimeout: () {});
  }

  void _beginGuest(RoomMembership member) {
    _upstream = _newLink((
      memberId: member.hostId,
      generation: member.generation,
    ), false);
    _startPoll(member);
    _timer ??= Timer.periodic(
      const Duration(milliseconds: 8),
      (_) => _update(),
    );
  }

  _Link _newLink(GuestConnection key, bool initiator) {
    final link = _Link(key, _now);
    _links[key] = link;
    link.deadline = Timer(
      handshakeTimeout,
      () => _drop(link, 'Direct connection or game handshake timed out'),
    );
    link.peer = Future.sync(
      () => peers.create(
        initiator: initiator,
        onSignal: (signal) => _queueOutgoingSignal(link, signal),
      ),
    );
    unawaited(_open(link));
    return link;
  }

  Future<void> _open(_Link link) async {
    try {
      final peer = await link.peer;
      if (!_owns(link)) return;
      final channel = await peer.opened;
      if (!_owns(link)) return;
      link.channel = channel;
      link.lastReceived = _now;
      link.subscription = channel.messages.listen(
        (message) => _read(link, message),
        onError: (Object error) => _drop(link, 'DataChannel error: $error'),
        onDone: () => _drop(link, 'DataChannel closed'),
      );
      _inspectCandidates(link);
      if (!isHost) {
        _send(link, PacketType.hello, {
          'memberId': _membership!.memberId,
          'spec': roomSpec!.toJson(),
          'recovery': _memberRecoveryKey,
        });
      }
    } catch (error) {
      _drop(link, 'Direct connection failed: $error');
    }
  }

  void _queueOutgoingSignal(_Link link, PeerSignal signal) {
    final member = _membership!;
    link.outgoing = link.outgoing.then((_) async {
      if (!_owns(link)) return;
      try {
        await signaling.sendSignal(
          member,
          link.key.memberId,
          link.key.generation,
          signal,
        );
      } on SignalingException catch (error) {
        if (!_owns(link)) return;
        if (!link.ready) {
          _drop(link, 'Cannot exchange WebRTC signaling: $error');
        }
      } catch (error) {
        _drop(link, 'Cannot exchange WebRTC signaling: $error');
      }
    });
  }

  void _startPoll(RoomMembership member) => unawaited(_poll(member));

  Future<void> _poll(RoomMembership member) async {
    var cursor = 0;
    while (!_stopping && identical(_membership, member)) {
      try {
        final events = await signaling.readSignals(member, cursor);
        if (_stopping || !identical(_membership, member)) return;
        _signalingError = null;
        for (final event in events) {
          cursor = math.max(cursor, event.cursor);
          _handleSignalEvent(member, event);
        }
      } catch (error) {
        if (_stopping || !identical(_membership, member)) return;
        _signalingError = error.toString();
        if (error is SignalingException && !error.transient) {
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
    }
  }

  void _handleSignalEvent(RoomMembership member, SignalEvent event) {
    final key = (memberId: event.peerId, generation: event.generation);
    if (member.isHost && event.left) {
      _host?.releaseMember(event.peerId);
      for (final link
          in _links.values
              .where((link) => link.key.memberId == event.peerId)
              .toList()) {
        _drop(link, 'Guest left', unregister: false);
      }
      return;
    }
    if (member.isHost && event.signal == null) {
      final obsolete = _links.values
          .where(
            (link) =>
                link.key.memberId == key.memberId &&
                link.key.generation < key.generation &&
                !link.ready,
          )
          .toList();
      for (final link in obsolete) {
        _drop(link, 'Superseded negotiation', unregister: false);
      }
      if (!_links.containsKey(key)) _newLink(key, true);
      return;
    }
    final link = _links[key];
    final signal = event.signal;
    if (link == null || signal == null) return;
    link.incoming = link.incoming.then((_) async {
      if (!_owns(link)) return;
      try {
        final peer = await link.peer;
        if (_owns(link)) await peer.receiveSignal(signal);
      } catch (error) {
        _drop(link, 'WebRTC negotiation failed: $error');
      }
    });
  }

  void _read(_Link link, String data) {
    if (!_owns(link)) return;
    try {
      final packet = Packet.decode(
        data,
        roomId!,
        link.key.generation,
        protocolVersion,
      );
      if (isHost) {
        _readGuest(link, packet);
      } else {
        _readHost(link, packet);
      }
      link.lastReceived = _now;
    } on FormatException catch (error) {
      if (!link.ready) {
        if (isHost) {
          unawaited(_reject(link, error.message));
        } else {
          _drop(link, error.message);
        }
      }
    } catch (error) {
      _finish(NetStatus.failed, 'Simulation failed: $error');
    }
  }

  void _readGuest(_Link link, Packet packet) {
    final host = _host!;
    final body = packet.body;
    if (!link.ready) {
      if (packet.type != PacketType.hello ||
          body['memberId'] != link.key.memberId ||
          !host.spec.matches(RoomSpec.fromJson(readObject(body['spec'])))) {
        throw const FormatException('Incompatible game handshake');
      }
      final token = body['recovery'];
      final slot = host.attach(
        link.key,
        token == null ? null : readId(token, 'recovery key'),
        _now,
      );
      final other = _links.values
          .where(
            (candidate) =>
                candidate != link &&
                candidate.key.memberId == link.key.memberId,
          )
          .toList();
      link.guest = slot;
      link.deadline?.cancel();
      _send(link, PacketType.welcome, {
        ...host.snapshot(slot, checkpoint: true),
        'slot': slot.index,
        'recovery': slot.recoveryKey,
        'spec': host.spec.toJson(),
      });
      for (final old in other) {
        _drop(old, 'Replaced by a new connection', unregister: false);
      }
      return;
    }

    final slot = link.guest!;
    if (slot.generation != link.key.generation) return;
    switch (packet.type) {
      case PacketType.input:
        host.accept(slot, NetInputFrame.fromJson(body));
      case PacketType.neutral:
        host.neutralize(slot);
      case PacketType.checkpointRequest:
        if (_now >= link.nextCheckpoint) {
          link.nextCheckpoint =
              _now + const Duration(milliseconds: 250).inMicroseconds;
          _send(
            link,
            PacketType.checkpoint,
            host.snapshot(slot, checkpoint: true),
          );
        }
      case PacketType.ping:
        _send(link, PacketType.pong, {});
      case PacketType.pong:
        break;
      case PacketType.leave:
        _drop(link, 'Guest left', leave: true);
      default:
        throw const FormatException('Unexpected guest message');
    }
  }

  void _readHost(_Link link, Packet packet) {
    final body = packet.body;
    if (packet.type == PacketType.ended || packet.type == PacketType.reject) {
      final reason = packet.type == PacketType.ended
          ? 'Host closed the room'
          : readString(body['reason'], 'rejection', max: 512);
      _finish(
        packet.type == PacketType.ended ? NetStatus.ended : NetStatus.failed,
        reason,
      );
      return;
    }
    if (!link.ready) {
      if (packet.type != PacketType.welcome ||
          !roomSpec!.matches(RoomSpec.fromJson(readObject(body['spec'])))) {
        throw const FormatException('Incompatible host handshake');
      }
      final index = readInt(
        body['slot'],
        'slot',
        min: 1,
        max: roomSpec!.maxPlayers - 1,
      );
      final recovery = readId(body['recovery'], 'recovery key');
      if (_slot != null && (_slot != index || _memberRecoveryKey != recovery)) {
        throw const FormatException('Host changed the recovery slot or key');
      }
      _applyCheckpoint(body, index, welcome: true);
      _slot = index;
      _memberRecoveryKey = recovery;
      link.accepted = true;
      link.deadline?.cancel();
      _recoveryStart = null;
      _error = null;
      _setStatus(NetStatus.active);
      _firstJoin?.completeIfPending();
      return;
    }

    switch (packet.type) {
      case PacketType.frame:
        final frame = _frame;
        if (frame == null) {
          throw const FormatException('Frame sent to a state room');
        }
        final tick = readInt(body['tick'], 'confirmed tick', min: 1);
        final ack = _readAck(body);
        if (tick <= confirmedTick || ack < _ack) return;
        final result = frame.confirm(
          tick,
          _decodeInputs(body['inputs']),
          _readDigest(body),
        );
        if (result.recoveryTick != null) {
          _requestCheckpoint(link);
        } else if (frame.confirmedTick == tick) {
          _ack = ack;
          _commit(tick, result.committedEvents);
          _publishConfirmation(tick, frame.digest, ack);
        }
      case PacketType.snapshot:
        final state = _state;
        if (state == null) {
          throw const FormatException('Snapshot sent to a frame room');
        }
        final tick = readInt(body['tick'], 'snapshot tick', min: 1);
        final ack = _readAck(body);
        if (tick <= confirmedTick || ack < _ack) return;
        final snapshot = _decodeSnapshot(body);
        if (state.apply(tick, ack, snapshot.state, snapshot.digest, _now)) {
          _ack = ack;
          _publishConfirmation(tick, snapshot.digest, ack);
        }
      case PacketType.checkpoint:
        _applyCheckpoint(body, _slot!);
      case PacketType.ping:
        _send(link, PacketType.pong, {});
      case PacketType.pong:
        break;
      default:
        throw const FormatException('Unexpected host message');
    }
  }

  void _applyCheckpoint(JsonObject body, int slot, {bool welcome = false}) {
    final tick = readInt(body['tick'], 'checkpoint tick');
    final ack = _readAck(body);
    if (tick < confirmedTick || ack < _ack) {
      if (welcome) throw const FormatException('Host sent an old checkpoint');
      return;
    }
    final snapshot = _decodeSnapshot(body);
    final spec = roomSpec!;
    if (spec.mode == SyncMode.frame) {
      final inputs = _decodeInputs(body['inputs']);
      (_frame ??= FrameSync(
        simulation,
        codec,
        spec,
        slot,
      )).restore(tick, snapshot.state, snapshot.digest, inputs);
    } else {
      (_state ??= StateSync(
        simulation,
        spec,
        slot,
      )).restore(tick, ack, snapshot.state, snapshot.digest, _now);
    }
    _ack = ack;
    _lastCheckpoint = _guestTick = tick;
    _publishConfirmation(tick, snapshot.digest, ack, checkpoint: true);
    _startClock();
  }

  int _readAck(JsonObject body) =>
      readInt(body['ack'], 'input acknowledgment', max: _sequence);
  String _readDigest(JsonObject body) =>
      readString(body['digest'], 'state digest');

  ({S state, String digest}) _decodeSnapshot(JsonObject body) {
    final digest = _readDigest(body);
    late S state;
    try {
      state = codec.decode(body['state']);
    } catch (_) {
      throw const FormatException('Invalid simulation snapshot');
    }
    if (codec.digest(state) != digest) {
      throw const FormatException('Snapshot digest mismatch');
    }
    return (state: state, digest: digest);
  }

  List<NetInput> _decodeInputs(Object? data) {
    if (data is! List || data.length != roomSpec!.maxPlayers) {
      throw const FormatException('Invalid confirmed input set');
    }
    return List.unmodifiable(
      data.map((input) => NetInput.fromJson(readObject(input))),
    );
  }

  void _startClock() {
    final settings = roomSpec!.ticks;
    _clock = TickClock(settings.rate, settings.maxCatchUp, _now);
    _timer ??= Timer.periodic(
      const Duration(milliseconds: 8),
      (_) => _update(),
    );
  }

  void _update() {
    if (_stopping) return;
    try {
      final now = _now;
      for (final link in _links.values.toList()) {
        if (!link.ready) continue;
        if (now - link.lastReceived >= peerTimeout.inMicroseconds) {
          _drop(link, 'Peer stopped responding');
          continue;
        }
        if (now >= link.nextPing) {
          link.nextPing = now + Duration.microsecondsPerSecond;
          _send(link, PacketType.ping, {});
          if (link.localIce == null || link.remoteIce == null) {
            _inspectCandidates(link);
          }
        }
      }
      if (status == NetStatus.reconnecting &&
          _upstream == null &&
          now >= _nextRecovery) {
        _nextRecovery = maxCounter * Duration.microsecondsPerSecond;
        unawaited(_recover());
      }
      final host = _host;
      if (host != null) {
        for (final memberId in host.expire(now)) {
          unawaited(_unregisterGuest(memberId));
        }
      }
      if (status != NetStatus.active) return;
      final steps = _clock!.advance(now);
      for (var i = 0; i < steps; i++) {
        if (host != null) {
          _hostTick(host);
        } else {
          _guestStep();
        }
      }
    } catch (error) {
      _finish(NetStatus.failed, 'Network tick failed: $error');
    }
  }

  void _hostTick(HostRoom<S> host) {
    final local = _input.take();
    host.addLocal(local, ++_sequence);
    _lastInput = NetInputFrame(host.tick + 1, _sequence, local);
    final confirmed = host.step();
    _commit(confirmed.tick, readStepEvents(simulation));
    _publishConfirmation(confirmed.tick, confirmed.digest, _sequence);
    final frameRoom = host.spec.mode == SyncMode.frame;
    if (!frameRoom && confirmed.tick % host.spec.ticks.snapshotInterval != 0) {
      return;
    }
    final inputs = frameRoom
        ? confirmed.inputs.map((input) => input.toJson()).toList()
        : null;
    if (_links.isEmpty) return;
    final snapshot = frameRoom ? null : codec.encode(confirmed.state);
    for (final link in _links.values.toList()) {
      final slot = link.guest;
      if (slot == null || slot.generation != link.key.generation) continue;
      _send(link, frameRoom ? PacketType.frame : PacketType.snapshot, {
        'tick': confirmed.tick,
        'digest': confirmed.digest,
        'ack': slot.acknowledged,
        if (frameRoom) 'inputs': inputs else 'state': snapshot,
      });
    }
  }

  void _guestStep() {
    final link = _upstream;
    if (link == null || !link.ready) return;
    final spec = roomSpec!;
    if (_frame?.recovering ?? false) {
      _requestCheckpoint(link);
      return;
    }
    final nextTick = math.max(_guestTick + 1, confirmedTick + 1);
    if (nextTick >=
            confirmedTick +
                spec.ticks.predictionWindow -
                spec.ticks.inputLead ||
        (_state?.pendingInputs ?? 0) >= spec.ticks.predictionWindow) {
      return;
    }
    _guestTick = nextTick;
    final frame = NetInputFrame(
      nextTick + spec.ticks.inputLead - 1,
      ++_sequence,
      _input.take(),
    );
    _lastInput = frame;
    _frame?.schedule(frame);
    _frame?.predict(nextTick);
    _state?.schedule(frame);
    _send(link, PacketType.input, frame.toJson());
  }

  void _requestCheckpoint(_Link link) {
    if (_now < _nextCheckpoint) return;
    _nextCheckpoint = _now + Duration.microsecondsPerSecond;
    _send(link, PacketType.checkpointRequest, {});
  }

  void _publishConfirmation(
    int tick,
    String digest,
    int sequence, {
    bool checkpoint = false,
  }) {
    if (_confirmations.hasListener) {
      _confirmations.add((
        tick: tick,
        digest: digest,
        sequence: sequence,
        checkpoint: checkpoint,
      ));
    }
  }

  void _commit(int tick, List<String> ids) {
    if (_eventIds.isNotEmpty) {
      final cutoff = tick - roomSpec!.ticks.history;
      _eventIds.removeWhere((_, at) => at < cutoff);
    }
    for (final id in ids) {
      if (_eventIds.containsKey(id)) continue;
      _eventIds[id] = tick;
      _lastEventId = id;
      _events.add(id);
    }
  }

  void _discardLocalInput() {
    _input.clear();
    _frame?.clearLocal();
    _state?.clearLocal();
  }

  Future<void> _renew() async {
    if (_stopping || _renewing) return;
    _renewing = true;
    try {
      await signaling.renewRoom(_membership!);
      _signalingError = null;
    } catch (error) {
      if (!_stopping) _signalingError = error.toString();
    } finally {
      _renewing = false;
    }
  }

  Future<void> _recover() async {
    if (_stopping) return;
    final started = _recoveryStart!;
    if (_now - started >= reconnectGrace.inMicroseconds) {
      _finish(NetStatus.ended, 'Host offline or recovery period expired');
      return;
    }
    final member = _membership!;
    final requestId = _resumeRequestId ??= newCredential();
    try {
      final restored = await _register(
        () => signaling.joinRoom(
          member.roomId,
          resume: member,
          requestId: requestId,
        ),
      );
      if (_stopping) return;
      _resumeRequestId = null;
      _membership = restored;
      _beginGuest(restored);
    } catch (error) {
      if (_stopping) return;
      if (error is SignalingException && !error.transient) {
        _finish(
          NetStatus.ended,
          error.status == 404
              ? 'Host offline or room expired'
              : error.toString(),
        );
      } else {
        _error = error.toString();
        _nextRecovery = _now + const Duration(milliseconds: 650).inMicroseconds;
      }
    }
  }

  Future<void> _reject(_Link link, String reason) async {
    await _sendDirect(link, PacketType.reject, {'reason': reason});
    _drop(link, reason);
  }

  void _drop(
    _Link link,
    String reason, {
    bool leave = false,
    bool unregister = true,
  }) {
    if (!_owns(link)) return;
    _links.remove(link.key);
    unawaited(_closeLink(link));
    if (isHost) {
      _host?.disconnect(link.key, _now, leave: leave);
      if (unregister && (leave || _host?.slotFor(link.key.memberId) == null)) {
        unawaited(_unregisterGuest(link.key.memberId, link.key.generation));
      }
      return;
    }
    _upstream = null;
    _discardLocalInput();
    if (_memberRecoveryKey == null) {
      _finish(NetStatus.failed, reason);
      return;
    }
    _error = reason;
    _recoveryStart ??= _now;
    _nextRecovery = _now + const Duration(milliseconds: 350).inMicroseconds;
    _setStatus(NetStatus.reconnecting);
  }

  Future<void> _unregisterGuest(String id, [int? generation]) async {
    try {
      await signaling.leaveRoom(
        _membership!,
        guestId: id,
        generation: generation,
      );
    } on Exception {
      // Another generation may have been registered, or HTTP may be offline.
    }
  }

  void _inspectCandidates(_Link link) {
    if (link.inspecting) return;
    link.inspecting = true;
    unawaited(() async {
      try {
        final candidates = await (await link.peer).selectedCandidates();
        if (!_owns(link)) return;
        link.localIce = candidates.local;
        link.remoteIce = candidates.remote;
      } catch (_) {
        // Diagnostics can be unavailable during ICE selection or shutdown.
      } finally {
        link.inspecting = false;
      }
    }());
  }

  void _send(_Link link, PacketType type, JsonObject body) {
    unawaited(
      _sendDirect(link, type, body).then((success) {
        if (!success) _drop(link, 'DataChannel send failed');
      }),
    );
  }

  Future<bool> _sendDirect(_Link link, PacketType type, JsonObject body) async {
    try {
      final channel = link.channel;
      if (channel == null) return false;
      await channel.send(
        Packet(
          type,
          body,
        ).encode(roomId!, link.key.generation, protocolVersion),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _closeLink(_Link link) async {
    link.deadline?.cancel();
    await link.subscription?.cancel();
    try {
      await (await link.peer).close();
    } catch (_) {
      // Factory or transport already failed.
    }
  }

  bool _owns(_Link link) => !_stopping && identical(_links[link.key], link);

  void _requireIdle() {
    if (status != NetStatus.idle) {
      throw StateError('Create a new session for another room');
    }
  }

  void _checkCompatibility(RoomSpec spec) {
    if (gameId != spec.gameId ||
        protocolVersion != spec.protocolVersion ||
        simulationVersion != spec.simulationVersion) {
      throw const FormatException(
        'Incompatible game, protocol or simulation version',
      );
    }
  }

  void _finish(NetStatus terminal, String reason) {
    if (_stopping) return;
    _error = reason;
    unawaited(_shutdown(terminal));
  }

  void _setStatus(NetStatus status) {
    if (_status == status) return;
    _status = status;
    _statusChanges.add(status);
  }
}

final class _Link {
  _Link(this.key, this.lastReceived);
  final GuestConnection key;
  late Future<NetPeer> peer;
  NetTransport? channel;
  StreamSubscription<String>? subscription;
  Timer? deadline;
  GuestSlot? guest;
  bool accepted = false, inspecting = false;
  int lastReceived, nextPing = 0, nextCheckpoint = 0;
  String? localIce, remoteIce;
  Future<void> incoming = Future.value(), outgoing = Future.value();
  bool get ready => accepted || guest != null;
}

extension on Completer<void> {
  void completeIfPending() {
    if (!isCompleted) complete();
  }
}
