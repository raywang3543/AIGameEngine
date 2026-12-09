import 'dart:convert';

typedef JsonObject = Map<String, Object?>;

const maxCounter = 0x7fffffff;
const maxPacketBytes = 64 * 1024;

enum SyncMode { frame, state }

int readInt(Object? value, String name, {int min = 0, int max = maxCounter}) {
  if (value is! int || value < min || value > max) {
    throw FormatException('Invalid $name');
  }
  return value;
}

String readString(Object? value, String name, {int max = 128}) {
  if (value is! String || value.isEmpty || value.length > max) {
    throw FormatException('Invalid $name');
  }
  return value;
}

String readId(Object? value, String name) {
  final id = readString(value, name, max: 64);
  if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) {
    throw FormatException('Invalid $name');
  }
  return id;
}

JsonObject readObject(Object? value) {
  if (value is! JsonObject) throw const FormatException('Expected an object');
  return value;
}

final class TickSettings {
  TickSettings({
    this.rate = 30,
    this.snapshotInterval = 3,
    this.inputLead = 3,
    this.predictionWindow = 12,
    this.history = 120,
    this.maxCatchUp = 5,
    this.interpolationDelay = 6,
  }) {
    readInt(rate, 'tick rate', min: 10, max: 120);
    readInt(history, 'history', min: 16, max: 600);
    readInt(predictionWindow, 'prediction window', min: 2, max: history - 1);
    readInt(inputLead, 'input lead', min: 1, max: predictionWindow - 1);
    readInt(
      snapshotInterval,
      'snapshot interval',
      min: 1,
      max: predictionWindow,
    );
    readInt(maxCatchUp, 'catch-up limit', min: 1, max: predictionWindow);
    readInt(
      interpolationDelay,
      'interpolation delay',
      min: 1,
      max: history - 1,
    );
  }

  factory TickSettings.fromJson(JsonObject json) => TickSettings(
    rate: readInt(json['rate'], 'rate'),
    snapshotInterval: readInt(json['snapshotInterval'], 'snapshotInterval'),
    inputLead: readInt(json['inputLead'], 'inputLead'),
    predictionWindow: readInt(json['predictionWindow'], 'predictionWindow'),
    history: readInt(json['history'], 'history'),
    maxCatchUp: readInt(json['maxCatchUp'], 'maxCatchUp'),
    interpolationDelay: readInt(
      json['interpolationDelay'],
      'interpolationDelay',
    ),
  );

  final int rate,
      snapshotInterval,
      inputLead,
      predictionWindow,
      history,
      maxCatchUp,
      interpolationDelay;

  JsonObject toJson() => {
    'rate': rate,
    'snapshotInterval': snapshotInterval,
    'inputLead': inputLead,
    'predictionWindow': predictionWindow,
    'history': history,
    'maxCatchUp': maxCatchUp,
    'interpolationDelay': interpolationDelay,
  };
}

final class RoomSpec {
  RoomSpec({
    required this.gameId,
    required this.mode,
    this.protocolVersion = 1,
    required this.simulationVersion,
    TickSettings? ticks,
    this.maxPlayers = 4,
  }) : ticks = ticks ?? TickSettings() {
    readId(gameId, 'game ID');
    readInt(protocolVersion, 'protocol version', min: 1);
    readInt(simulationVersion, 'simulation version', min: 1);
    readInt(maxPlayers, 'player limit', min: 2, max: 4);
  }

  factory RoomSpec.fromJson(JsonObject json) {
    final mode = json['mode'];
    if (mode != 'frame' && mode != 'state') {
      throw const FormatException('Unknown synchronization mode');
    }
    return RoomSpec(
      gameId: readId(json['gameId'], 'game ID'),
      mode: mode == 'frame' ? SyncMode.frame : SyncMode.state,
      protocolVersion: readInt(json['protocolVersion'], 'protocol version'),
      simulationVersion: readInt(
        json['simulationVersion'],
        'simulation version',
      ),
      maxPlayers: readInt(json['maxPlayers'], 'player limit'),
      ticks: TickSettings.fromJson(readObject(json['ticks'])),
    );
  }

  final String gameId;
  final SyncMode mode;
  final int protocolVersion, simulationVersion, maxPlayers;
  final TickSettings ticks;
  int get tickRate => ticks.rate;

  JsonObject toJson() => {
    'gameId': gameId,
    'mode': mode.name,
    'protocolVersion': protocolVersion,
    'simulationVersion': simulationVersion,
    'maxPlayers': maxPlayers,
    'ticks': ticks.toJson(),
  };

  bool matches(RoomSpec other) =>
      jsonEncode(toJson()) == jsonEncode(other.toJson());
}

enum PacketType {
  hello,
  welcome,
  input,
  neutral,
  frame,
  snapshot,
  checkpointRequest,
  checkpoint,
  leave,
  ended,
  reject,
  ping,
  pong,
}

final class Packet {
  Packet(this.type, this.body);
  final PacketType type;
  final JsonObject body;

  String encode(String room, int generation, int version) {
    final message = jsonEncode({
      'type': type.name,
      'room': room,
      'generation': generation,
      'version': version,
      'body': body,
    });
    if (utf8.encode(message).length > maxPacketBytes) {
      throw const FormatException('Game packet too large');
    }
    return message;
  }

  static Packet decode(String data, String room, int generation, int version) {
    if (data.length > maxPacketBytes ||
        utf8.encode(data).length > maxPacketBytes) {
      throw const FormatException('Game packet too large');
    }
    final envelope = readObject(jsonDecode(data));
    if (envelope['room'] != room ||
        envelope['generation'] != generation ||
        envelope['version'] != version) {
      throw const FormatException('Game packet belongs to another connection');
    }
    final name = envelope['type'];
    final type = PacketType.values.asNameMap()[name];
    if (type == null) throw const FormatException('Unknown packet type');
    return Packet(type, readObject(envelope['body']));
  }
}
