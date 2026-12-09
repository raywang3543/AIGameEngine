import '../input_controller.dart';
import 'gamepad_adapter.dart';

typedef PadButton = ({bool pressed, double value});

class PadSample {
  PadSample(this.index, this.id, this.mapping, this.axes, this.buttons);
  final int index;
  final String id, mapping;
  final List<double> axes;
  final List<PadButton> buttons;
}

class _Pad {
  _Pad(this.id, this.mapping, this.source);
  final String id, mapping;
  final InputSource? source;
  Map<InputControl, Object> previous = {};
}

class SampledGamepads implements GamepadAdapter {
  SampledGamepads(this.controller, this.readPads);
  final InputController controller;
  final List<PadSample>? Function() readPads;
  final _pads = <int, _Pad>{};
  bool _disposed = false;
  @override
  GamepadStatus status = GamepadStatus.awaitingInput;

  static final _buttons = [
    for (final name in [
      'south',
      'east',
      'west',
      'north',
      'leftShoulder',
      'rightShoulder',
      'leftTrigger',
      'rightTrigger',
      'select',
      'start',
      'leftThumb',
      'rightThumb',
      'dpadUp',
      'dpadDown',
      'dpadLeft',
      'dpadRight',
      'home',
    ])
      InputControl(DeviceKind.gamepad, ControlKind.button, name),
  ];
  static final _triggers = [
    for (final name in ['leftTrigger', 'rightTrigger'])
      InputControl(DeviceKind.gamepad, ControlKind.axis, name),
  ];
  static final _sticks = [
    for (final name in ['leftStick', 'rightStick'])
      InputControl(DeviceKind.gamepad, ControlKind.vector, name),
  ];

  @override
  void poll() {
    if (_disposed || controller.isSuspended) return;
    List<PadSample>? pads;
    try {
      pads = readPads();
    } catch (_) {
      reset();
      status = GamepadStatus.blocked;
      return;
    }
    if (pads == null) {
      reset();
      status = GamepadStatus.unsupported;
      return;
    }
    commitGamepadSample(controller, () => _sync(pads!));
    status = pads.isEmpty
        ? GamepadStatus.awaitingInput
        : GamepadStatus.connected;
  }

  void _sync(List<PadSample> pads) {
    final present = {for (final sample in pads) sample.index};
    for (final index
        in _pads.keys.where((i) => !present.contains(i)).toList()) {
      _pads.remove(index)?.source?.close();
    }
    for (final sample in pads) {
      var pad = _pads[sample.index];
      final fresh =
          pad == null || pad.id != sample.id || pad.mapping != sample.mapping;
      if (fresh) {
        pad?.source?.close();
        final source = sample.mapping == 'standard'
            ? controller.openSource(
                DeviceKind.gamepad,
                'gamepad/${sample.index}',
              )
            : null;
        pad = _pads[sample.index] = _Pad(sample.id, sample.mapping, source);
      }
      final source = pad.source;
      if (source == null) continue;
      final values = _standard(sample);
      final changes = {
        for (final e in values.entries)
          if (e.value != pad.previous[e.key]) e.key: e.value,
      };
      if (changes.isNotEmpty) {
        commitSourceValues(source, changes, baseline: fresh);
      }
      pad.previous = values;
    }
  }

  Map<InputControl, Object> _standard(PadSample sample) {
    double axis(int i) =>
        i < sample.axes.length && sample.axes[i].isFinite ? sample.axes[i] : 0;
    PadButton button(int i) => i < sample.buttons.length
        ? sample.buttons[i]
        : (pressed: false, value: 0.0);
    return {
      for (var i = 0; i < _buttons.length; i++) _buttons[i]: button(i).pressed,
      for (var i = 0; i < 2; i++)
        _triggers[i]: button(6 + i).value.isFinite
            ? button(6 + i).value.clamp(0.0, 1.0)
            : 0.0,
      for (var i = 0; i < 2; i++)
        _sticks[i]: InputVector(axis(2 * i), -axis(2 * i + 1)),
    };
  }

  @override
  void reset() {
    for (final pad in _pads.values) {
      pad.source?.close();
    }
    _pads.clear();
    status = GamepadStatus.awaitingInput;
  }

  @override
  void dispose() {
    reset();
    _disposed = true;
  }
}
