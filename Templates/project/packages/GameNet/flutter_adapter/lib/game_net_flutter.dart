import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:game_net/game_net.dart';

/// Reliable, ordered WebRTC DataChannels. With no ICE servers configured,
/// candidates are gathered from the local interfaces for LAN play.
final class WebRtcPeerFactory implements NetPeerFactory {
  const WebRtcPeerFactory({this.iceServers = const []});

  final List<Map<String, Object?>> iceServers;

  @override
  Future<NetPeer> create({
    required bool initiator,
    required void Function(PeerSignal signal) onSignal,
  }) async {
    final connection = await createPeerConnection({'iceServers': iceServers});
    final peer = _WebRtcPeer(connection, initiator, onSignal);
    if (initiator) unawaited(peer._offer());
    return peer;
  }
}

final class _WebRtcPeer implements NetPeer {
  _WebRtcPeer(this._connection, this._initiator, this._onSignal) {
    // Negotiation can fail before the session resumes from await create().
    unawaited(_opened.future.then<void>((_) {}, onError: (Object _) {}));
    _connection.onIceCandidate = (candidate) {
      final address = candidate.candidate;
      if (_closing == null && address != null && address.isNotEmpty) {
        _onSignal(
          PeerSignal(SignalKind.ice, {
            'candidate': address,
            'mid': candidate.sdpMid,
            'line': candidate.sdpMLineIndex,
          }),
        );
      }
    };
    _connection.onDataChannel = _attach;
    _connection.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _lost();
      }
    };
  }

  static const _label = 'gamenet-v1';
  final RTCPeerConnection _connection;
  final bool _initiator;
  final void Function(PeerSignal) _onSignal;
  final _opened = Completer<NetTransport>();
  final _earlyIce = <RTCIceCandidate>[];
  bool _remoteDescription = false;
  _WebRtcTransport? _transport;
  Future<void>? _closing;

  @override
  Future<NetTransport> get opened => _opened.future;

  Future<void> _offer() async {
    try {
      final channel = await _connection.createDataChannel(
        _label,
        RTCDataChannelInit()..ordered = true,
      );
      _attach(channel);
      if (_closing != null) return;
      final offer = await _connection.createOffer();
      await _setLocal(offer, SignalKind.offer);
    } catch (error, stack) {
      if (!_opened.isCompleted) _opened.completeError(error, stack);
    }
  }

  Future<void> _setLocal(
    RTCSessionDescription description,
    SignalKind kind,
  ) async {
    await _connection.setLocalDescription(description);
    if (_closing != null) return;
    final sdp = description.sdp;
    if (sdp == null || sdp.isEmpty) {
      throw StateError('Missing WebRTC description');
    }
    _onSignal(PeerSignal(kind, {'sdp': sdp}));
  }

  @override
  Future<void> receiveSignal(PeerSignal signal) async {
    if (_closing != null) return;
    switch (signal.kind) {
      case SignalKind.ice:
        final candidate = RTCIceCandidate(
          signal.payload['candidate'] as String,
          signal.payload['mid'] as String?,
          signal.payload['line'] as int?,
        );
        if (_remoteDescription) {
          await _connection.addCandidate(candidate);
        } else {
          if (_earlyIce.length >= 128) {
            throw StateError('Too many early ICE candidates');
          }
          _earlyIce.add(candidate);
        }
      case SignalKind.offer:
      case SignalKind.answer:
        if (_remoteDescription ||
            (_initiator != (signal.kind == SignalKind.answer))) {
          throw StateError('Unexpected WebRTC description');
        }
        await _connection.setRemoteDescription(
          RTCSessionDescription(
            signal.payload['sdp'] as String,
            signal.kind.name,
          ),
        );
        if (_closing != null) return;
        _remoteDescription = true;
        for (final candidate in _earlyIce) {
          if (_closing != null) return;
          await _connection.addCandidate(candidate);
        }
        _earlyIce.clear();
        if (!_initiator && _closing == null) {
          await _setLocal(await _connection.createAnswer(), SignalKind.answer);
        }
    }
  }

  void _attach(RTCDataChannel channel) {
    if (_closing != null || channel.label != _label || _transport != null) {
      unawaited(channel.close().catchError((Object _) {}));
      return;
    }
    final transport = _transport = _WebRtcTransport(channel);
    void update(RTCDataChannelState? state) {
      if (state == RTCDataChannelState.RTCDataChannelOpen &&
          !_opened.isCompleted) {
        _opened.complete(transport);
      } else if (state == RTCDataChannelState.RTCDataChannelClosed ||
          state == RTCDataChannelState.RTCDataChannelClosing) {
        _lost();
      }
    }

    channel.onDataChannelState = update;
    update(channel.state);
  }

  void _lost() {
    _transport?.endMessages();
    if (!_opened.isCompleted) {
      _opened.completeError(StateError('WebRTC DataChannel closed'));
    }
  }

  @override
  Future<({String? local, String? remote})> selectedCandidates() async {
    final reports = await _connection.getStats();
    final byId = {for (final report in reports) report.id: report};
    final selectedId = reports
        .where((report) => report.type == 'transport')
        .map((report) => report.values['selectedCandidatePairId'])
        .whereType<String>()
        .firstOrNull;
    final pair =
        byId[selectedId] ??
        reports
            .where(
              (report) =>
                  report.type == 'candidate-pair' &&
                  (report.values['selected'] == true ||
                      (report.values['state'] == 'succeeded' &&
                          report.values['nominated'] == true)),
            )
            .firstOrNull;
    return (
      local:
          byId[pair?.values['localCandidateId']]?.values['candidateType']
              as String?,
      remote:
          byId[pair?.values['remoteCandidateId']]?.values['candidateType']
              as String?,
    );
  }

  @override
  Future<void> close() {
    if (_closing case final closing?) return closing;
    final completion = Completer<void>();
    _closing = completion.future;
    _connection
      ..onIceCandidate = null
      ..onDataChannel = null
      ..onConnectionState = null;
    _lost();
    unawaited(
      () async {
        try {
          await _transport?.close();
        } finally {
          try {
            await _connection.close();
          } finally {
            await _connection.dispose();
          }
        }
      }().then(completion.complete, onError: completion.completeError),
    );
    return completion.future;
  }
}

final class _WebRtcTransport implements NetTransport {
  _WebRtcTransport(this._channel) {
    _channel.onMessage = (message) {
      if (message.isBinary ||
          message.text.length > 64 * 1024 ||
          _messages.isClosed) {
        return;
      }
      if (!_listening && ++_bufferedBeforeListen > 32) {
        endMessages();
        return;
      }
      _messages.add(message.text);
    };
  }

  final RTCDataChannel _channel;
  late final _messages = StreamController<String>(
    onListen: () => _listening = true,
  );
  bool _listening = false;
  int _bufferedBeforeListen = 0;
  Future<void>? _closing;

  @override
  Stream<String> get messages => _messages.stream;

  @override
  Future<void> send(String message) async {
    if (_messages.isClosed ||
        _channel.state != RTCDataChannelState.RTCDataChannelOpen) {
      throw StateError('DataChannel is closed');
    }
    if ((_channel.bufferedAmount ?? 0) > 256 * 1024) {
      throw StateError('DataChannel send buffer is full');
    }
    await _channel.send(RTCDataChannelMessage(message));
  }

  void endMessages() {
    _channel.onMessage = null;
    if (!_messages.isClosed) unawaited(_messages.close());
  }

  @override
  Future<void> close() {
    _channel.onDataChannelState = null;
    endMessages();
    return _closing ??= _channel.close();
  }
}
