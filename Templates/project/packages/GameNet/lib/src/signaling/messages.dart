import 'dart:convert';
import 'dart:math';

import '../protocol.dart';
import '../transport.dart';

String newCredential([int bytes = 24]) {
  final random = Random.secure();
  return base64Url
      .encode(List.generate(bytes, (_) => random.nextInt(256)))
      .replaceAll('=', '');
}

final class RoomMembership {
  const RoomMembership({
    required this.roomId,
    required this.memberId,
    required this.hostId,
    required this.credential,
    required this.generation,
    required this.spec,
  });

  factory RoomMembership.fromJson(JsonObject json) => RoomMembership(
    roomId: readId(json['roomId'], 'room ID'),
    memberId: readId(json['memberId'], 'member ID'),
    hostId: readId(json['hostId'], 'host ID'),
    credential: readId(json['credential'], 'member credential'),
    generation: readInt(json['generation'], 'connection generation', min: 1),
    spec: RoomSpec.fromJson(readObject(json['spec'])),
  );

  final String roomId, memberId, hostId, credential;
  final int generation;
  final RoomSpec spec;
  bool get isHost => memberId == hostId;

  JsonObject toJson() => {
    'roomId': roomId,
    'memberId': memberId,
    'hostId': hostId,
    'credential': credential,
    'generation': generation,
    'spec': spec.toJson(),
  };
}

final class SignalEvent {
  SignalEvent(
    this.cursor,
    this.peerId,
    this.generation,
    this.signal, {
    this.left = false,
  });

  factory SignalEvent.fromJson(JsonObject json) {
    final signal = json['signal'];
    return SignalEvent(
      readInt(json['cursor'], 'cursor', min: 1),
      readId(json['peerId'], 'peer ID'),
      readInt(json['generation'], 'generation', min: 1),
      signal == null ? null : PeerSignal.fromJson(readObject(signal)),
      left: json['left'] == true,
    );
  }

  final int cursor, generation;
  final String peerId;
  final PeerSignal? signal;
  final bool left;

  JsonObject toJson() => {
    'cursor': cursor,
    'peerId': peerId,
    'generation': generation,
    'signal': signal?.toJson(),
    if (left) 'left': true,
  };
}

final class SignalingException implements Exception {
  const SignalingException(this.status, this.message);
  final int status;
  final String message;
  bool get transient => status == 0 || status >= 500 || status == 429;
  @override
  String toString() => message;
}
