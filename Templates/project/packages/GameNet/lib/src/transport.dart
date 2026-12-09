import 'protocol.dart';

enum SignalKind { offer, answer, ice }

final class PeerSignal {
  PeerSignal(this.kind, this.payload);

  factory PeerSignal.fromJson(JsonObject json) {
    final kind = SignalKind.values.asNameMap()[json['kind']];
    if (kind == null) throw const FormatException('Unknown signal');
    final payload = readObject(json['payload']);
    switch (kind) {
      case SignalKind.offer:
      case SignalKind.answer:
        readString(payload['sdp'], 'SDP', max: 24 * 1024);
      case SignalKind.ice:
        readString(payload['candidate'], 'ICE candidate', max: 4096);
        if (payload['mid'] != null) readString(payload['mid'], 'ICE mid');
        if (payload['line'] != null) {
          readInt(payload['line'], 'ICE line', max: 64);
        }
    }
    return PeerSignal(kind, payload);
  }

  final SignalKind kind;
  final JsonObject payload;
  JsonObject toJson() => {'kind': kind.name, 'payload': payload};
}

abstract interface class NetTransport {
  /// Ordered messages. The stream closes when the connection is lost.
  Stream<String> get messages;
  Future<void> send(String message);
  Future<void> close();
}

abstract interface class NetPeer {
  Future<NetTransport> get opened;
  Future<void> receiveSignal(PeerSignal signal);
  Future<({String? local, String? remote})> selectedCandidates();
  Future<void> close();
}

abstract interface class NetPeerFactory {
  Future<NetPeer> create({
    required bool initiator,
    required void Function(PeerSignal signal) onSignal,
  });
}
