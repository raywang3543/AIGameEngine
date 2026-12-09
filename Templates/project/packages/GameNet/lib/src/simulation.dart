import 'dart:convert';
import 'dart:math' as math;

import 'protocol.dart';

const netAxisLimit = 127;
const netEdgeLimit = 255;
const _maxControls = 16;

int quantizeAxis(double value) =>
    value.isFinite ? (value.clamp(-1.0, 1.0) * netAxisLimit).round() : 0;

typedef NetButton = ({bool held, int presses, int releases});

final class NetInput {
  NetInput({
    Map<String, int> axes = const {},
    Map<String, NetButton> buttons = const {},
  }) : axes = Map.unmodifiable(axes),
       buttons = Map.unmodifiable(buttons) {
    if (axes.length > _maxControls || buttons.length > _maxControls) {
      throw const FormatException('Too many input controls');
    }
    for (final entry in axes.entries) {
      readId(entry.key, 'axis');
      readInt(entry.value, 'axis value', min: -netAxisLimit, max: netAxisLimit);
    }
    for (final entry in buttons.entries) {
      readId(entry.key, 'button');
      readInt(entry.value.presses, 'press count', max: netEdgeLimit);
      readInt(entry.value.releases, 'release count', max: netEdgeLimit);
    }
  }

  factory NetInput.fromJson(JsonObject json) {
    final axes = readObject(json['axes']);
    final buttons = readObject(json['buttons']);
    return NetInput(
      axes: {
        for (final entry in axes.entries)
          entry.key: readInt(
            entry.value,
            'axis',
            min: -netAxisLimit,
            max: netAxisLimit,
          ),
      },
      buttons: {
        for (final entry in buttons.entries)
          entry.key: _decodeButton(entry.value),
      },
    );
  }

  static NetButton _decodeButton(Object? value) {
    if (value is! List || value.length != 3 || value.first is! bool) {
      throw const FormatException('Invalid button state');
    }
    return (
      held: value[0] as bool,
      presses: readInt(value[1], 'press count', max: netEdgeLimit),
      releases: readInt(value[2], 'release count', max: netEdgeLimit),
    );
  }

  static final neutral = NetInput();
  final Map<String, int> axes;
  final Map<String, NetButton> buttons;

  NetInput sustained() => NetInput(
    axes: axes,
    buttons: {
      for (final entry in buttons.entries)
        entry.key: (held: entry.value.held, presses: 0, releases: 0),
    },
  );

  JsonObject toJson() => {
    'axes': axes,
    'buttons': {
      for (final entry in buttons.entries)
        entry.key: [
          entry.value.held,
          entry.value.presses,
          entry.value.releases,
        ],
    },
  };

  @override
  bool operator ==(Object other) =>
      other is NetInput &&
      axes.length == other.axes.length &&
      buttons.length == other.buttons.length &&
      axes.entries.every((entry) => other.axes[entry.key] == entry.value) &&
      buttons.entries.every((entry) => other.buttons[entry.key] == entry.value);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(
      axes.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
    Object.hashAllUnordered(
      buttons.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );
}

final class InputAccumulator {
  NetInput _pending = NetInput.neutral;

  void add(NetInput input) {
    final buttons = <String, NetButton>{
      for (final entry in _pending.buttons.entries)
        if (entry.value.presses > 0 || entry.value.releases > 0)
          entry.key: (
            held: false,
            presses: entry.value.presses,
            releases: entry.value.releases,
          ),
    };
    for (final entry in input.buttons.entries) {
      final previous = _pending.buttons[entry.key];
      buttons[entry.key] = (
        held: entry.value.held,
        presses: math.min(
          netEdgeLimit,
          entry.value.presses + (previous?.presses ?? 0),
        ),
        releases: math.min(
          netEdgeLimit,
          entry.value.releases + (previous?.releases ?? 0),
        ),
      );
    }
    _pending = NetInput(axes: input.axes, buttons: buttons);
  }

  NetInput take() {
    final result = _pending;
    _pending = result.sustained();
    return result;
  }

  void clear() => _pending = NetInput.neutral;
}

final class NetInputFrame {
  NetInputFrame(this.tick, this.sequence, this.input) {
    readInt(tick, 'input tick', min: 1);
    readInt(sequence, 'input sequence', min: 1);
  }
  factory NetInputFrame.fromJson(JsonObject json) => NetInputFrame(
    readInt(json['tick'], 'input tick', min: 1),
    readInt(json['sequence'], 'input sequence', min: 1),
    NetInput.fromJson(readObject(json['input'])),
  );
  final int tick, sequence;
  final NetInput input;

  JsonObject toJson() => {
    'tick': tick,
    'sequence': sequence,
    'input': input.toJson(),
  };
}

/// Saved values must be immutable or independent copies. The session retains
/// them across steps and may expose them to presentation code.
abstract interface class NetSimulation<S> {
  void step(int tick, List<NetInput> inputs);
  S save();
  void restore(S state);
}

/// Implement on a simulation to expose the stable IDs produced by its last
/// step. Frame clients publish IDs after verification. State rooms publish on
/// the host; games can put replicated event state in their snapshot schema.
abstract interface class NetEventSource {
  Iterable<String> get stepEventIds;
}

abstract interface class SnapshotCodec<S> {
  Object? encode(S state);
  S decode(Object? payload);
  String digest(S state);
}

/// FNV-1a over canonical UTF-8 JSON. Use JSON integers within the exact
/// JavaScript integer range and serialize all simulation-affecting state.
String canonicalDigest(Object? value) {
  Object? canonical(Object? value) {
    if (value is List) return value.map(canonical).toList();
    if (value is Map<String, Object?>) {
      final keys = value.keys.toList()..sort();
      return {for (final key in keys) key: canonical(value[key])};
    }
    return value;
  }

  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(jsonEncode(canonical(value)))) {
    final low = (hash ^ byte).toUnsigned(32);
    // Split the multiplication to keep every integer exactly representable on Web.
    hash = (low * 0x193 + ((low & 0xff) << 24)).toUnsigned(32);
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

final class NetPresentation<S> {
  const NetPresentation({
    required this.local,
    required this.older,
    required this.newer,
    required this.olderTick,
    required this.newerTick,
    required this.alpha,
  });

  final S local, older, newer;
  final int olderTick, newerTick;
  final double alpha;
}
