import 'dart:math' as math;
part 'controls.dart';
part 'actions.dart';
part 'bindings.dart';
part 'binding_resolver.dart';
part 'input_frame.dart';

/// Aggregates device events until the host publishes its next immutable frame.
final class InputController {
  InputController(Iterable<ActionMap> maps, String initialMapId) {
    final ids = <String>{};
    for (final map in maps) {
      if (_maps.containsKey(map.id)) {
        throw ArgumentError('Duplicate map: ${map.id}');
      }
      _maps[map.id] = map;
      for (final action in map.actions) {
        if (!ids.add(action.id)) {
          throw ArgumentError('Duplicate action: ${action.id}');
        }
        _known.add(action);
      }
    }
    _active = _map(initialMapId);
    _frame = InputFrame._(0, activeMapId, _known, {});
  }

  final _maps = <String, ActionMap>{};
  final _known = <InputAction>{};
  final _sources = <String, InputSource>{};
  final _values = <InputAction, Object>{};
  final _presses = <ButtonAction, int>{}, _releases = <ButtonAction, int>{};
  final _onReset = <void Function()>{};
  Set<InputAction>? _pendingSample;
  late ActionMap _active;
  late InputFrame _frame;
  bool _suspended = false, _disposed = false;
  String get activeMapId => _active.id;
  bool get isSuspended => _suspended;
  InputFrame get frame => _frame;
  ActionMap _map(String id) =>
      _maps[id] ?? (throw ArgumentError.value(id, 'map', 'Unknown map'));
  void _checkAlive() {
    if (_disposed) throw StateError('Disposed input controller');
  }

  InputSource openSource(DeviceKind kind, String id) {
    _checkAlive();
    _validId(id, 'source');
    if (_sources.containsKey(id)) throw ArgumentError('Duplicate source: $id');
    return _sources[id] = InputSource._(this, kind, id);
  }

  bool isBound(InputControl control) => _active._affected.containsKey(control);

  void activateMap(String id) {
    _checkAlive();
    final next = _map(id);
    if (identical(next, _active)) return;
    _active = next;
    _reset();
  }

  void suspend() {
    if (_disposed || _suspended) return;
    _suspended = true;
    _reset();
  }

  void resume() {
    _checkAlive();
    if (!_suspended) return;
    _reset();
    _suspended = false;
  }

  void _reset() {
    for (final callback in _onReset.toList()) {
      callback();
    }
    for (final source in _sources.values) {
      source._latched.clear();
      source._blocked
        ..clear()
        ..addAll(
          source._values.keys.where((c) => !_neutral(c, source._values[c])),
        );
    }
    _values.clear();
    _presses.clear();
    _releases.clear();
  }

  bool _neutral(InputControl control, Object? value) {
    if (value == null ||
        value == false ||
        value == 0 ||
        value == const InputVector.zero()) {
      return true;
    }
    if (control.kind == ControlKind.button) return false;
    final actions = _active._affected[control];
    if (actions == null) return false;
    for (final action in actions) {
      for (final binding in _active._byAction[action]!) {
        if (!binding.controls.contains(control)) continue;
        if (value is InputVector &&
            value.magnitude > binding._vector!.deadZone) {
          return false;
        }
        if (value is double &&
            (binding._kind == _BindingKind.axisButton
                ? value > binding._release
                : value.abs() > binding._axis!.deadZone)) {
          return false;
        }
      }
    }
    return true;
  }

  void _recompute(Set<InputAction> affected) {
    if (_suspended) return;
    final pending = _pendingSample;
    if (pending != null) {
      pending.addAll(affected);
      return;
    }
    for (final action in affected) {
      double best = 0;
      Object? selected;
      // Dart maps retain insertion order. Strict comparison preserves both tie breakers.
      for (final binding in _active._byAction[action]!) {
        for (final source in _sources.values) {
          if (source.kind != binding.controls.first.device) continue;
          final candidate = _resolve(binding, source);
          final strength = switch (candidate) {
            true => 1.0,
            double v => v.abs(),
            InputVector v => v.magnitude,
            _ => 0.0,
          };
          if (strength > best) {
            best = strength;
            selected = candidate;
          }
        }
      }
      if (action is ButtonAction &&
          (_values[action] == true) != (selected == true)) {
        final counts = selected == true ? _presses : _releases;
        counts[action] = (counts[action] ?? 0) + 1;
      }
      if (selected == null) {
        _values.remove(action);
      } else {
        _values[action] = selected;
      }
    }
  }

  InputFrame publishFrame() {
    _checkAlive();
    final snapshot = Map<InputAction, Object>.of(_values);
    for (final action in _active.actions.whereType<ButtonAction>()) {
      snapshot[action] = ButtonFrame._(
        _values[action] == true,
        _presses[action] ?? 0,
        _releases[action] ?? 0,
      );
    }
    _presses.clear();
    _releases.clear();
    return _frame = InputFrame._(
      _frame.number + 1,
      activeMapId,
      _known,
      snapshot,
    );
  }

  void dispose() {
    if (_disposed) return;
    suspend();
    _disposed = true;
    for (final source in _sources.values.toList()) {
      source.close();
    }
    _onReset.clear();
  }
}

// One browser poll observes all pads simultaneously, even when a button
// changes hands between two devices or a slot disappears during that sample.
void commitGamepadSample(InputController controller, void Function() apply) {
  final affected = <InputAction>{};
  controller._pendingSample = affected;
  try {
    apply();
  } finally {
    controller._pendingSample = null;
    controller._recompute(affected);
  }
}

/// An independently clearable device instance. Late writes after close are ignored.
final class InputSource {
  InputSource._(this._controller, this.kind, this.id);
  final InputController _controller;
  final DeviceKind kind;
  final String id;
  final _values = <InputControl, Object>{};
  final _blocked = <InputControl>{};
  final _latched = <InputBinding>{};
  bool _closed = false;

  void setButton(InputControl control, bool down) =>
      commitSourceValues(this, {control: down});
  void setAxis(InputControl control, double value) =>
      commitSourceValues(this, {control: value});
  void setVector(InputControl control, InputVector value) =>
      commitSourceValues(this, {control: value});

  void clear() {
    if (_closed) return;
    final affected = <InputAction>{
      for (final c in _values.keys) ...?_controller._active._affected[c],
    };
    _values.clear();
    _blocked.clear();
    _latched.clear();
    _controller._recompute(affected);
  }

  void close() {
    if (_closed) return;
    clear();
    _closed = true;
    _controller._sources.remove(id);
  }
}

// Package-internal atomic transaction for one physical event or device sample.
void commitSourceValues(
  InputSource source,
  Map<InputControl, Object> changes, {
  bool baseline = false,
}) {
  if (source._closed) return;
  final normalized = <InputControl, Object>{};
  for (final entry in changes.entries) {
    final control = entry.key, value = entry.value;
    if (control.device != source.kind) {
      throw ArgumentError('Wrong device for ${control.path}');
    }
    normalized[control] = switch ((control.kind, value)) {
      (ControlKind.button, bool v) => v,
      (ControlKind.axis, double v) when v.isFinite => v.clamp(-1.0, 1.0),
      (ControlKind.vector, InputVector v) => v._limited(),
      _ => throw ArgumentError(
        'Invalid ${control.kind} value for ${control.path}',
      ),
    };
  }
  final controller = source._controller;
  final affected = <InputAction>{};
  for (final entry in normalized.entries) {
    final c = entry.key, v = entry.value;
    final zero = v == false || v == 0 || v == const InputVector.zero();
    final wasBlocked = source._blocked.contains(c);
    if (wasBlocked || baseline) {
      if (controller._neutral(c, v)) {
        source._blocked.remove(c);
      } else if (baseline) {
        source._blocked.add(c);
      }
    }
    if (wasBlocked == source._blocked.contains(c) &&
        (zero ? !source._values.containsKey(c) : source._values[c] == v)) {
      continue;
    }
    if (zero) {
      source._values.remove(c);
    } else {
      source._values[c] = v;
    }
    affected.addAll(controller._active._affected[c] ?? const {});
  }
  controller._recompute(affected);
}

// Flutter adapters use these hooks to release captured pointers or lost keys.
void addInputResetListener(
  InputController controller,
  void Function() listener,
) => controller._onReset.add(listener);
void removeInputResetListener(
  InputController controller,
  void Function() listener,
) => controller._onReset.remove(listener);
