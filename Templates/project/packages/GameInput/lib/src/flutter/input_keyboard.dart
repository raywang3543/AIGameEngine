import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../input_controller.dart';

final class KeyboardInput {
  KeyboardInput(this.controller, [String id = 'keyboard'])
    : _source = controller.openSource(DeviceKind.keyboard, id) {
    addInputResetListener(controller, _onReset);
  }
  void _onReset() {
    // A key-up can be lost outside the focused game. Real key-downs after
    // resumption establish a new lifetime; map changes keep the existing one.
    if (controller.isSuspended) clear();
  }

  final InputController controller;
  final InputSource _source;
  final _held = <PhysicalKeyboardKey, InputControl>{};
  bool _disposed = false;

  static InputControl physical(PhysicalKeyboardKey key) => InputControl(
    DeviceKind.keyboard,
    ControlKind.button,
    'physical/${key.usbHidUsage}',
  );
  static InputControl logical(LogicalKeyboardKey key) => InputControl(
    DeviceKind.keyboard,
    ControlKind.button,
    'logical/${key.keyId}',
  );

  KeyEventResult handle(KeyEvent event) {
    if (_disposed || controller.isSuspended) return KeyEventResult.ignored;
    final key = event.physicalKey;
    final position = physical(key);
    final symbol = _held[key] ?? logical(event.logicalKey);
    final result = controller.isBound(position) || controller.isBound(symbol)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
    if (event.synthesized || event is KeyRepeatEvent) return result;
    if (event is KeyDownEvent && !_held.containsKey(key)) {
      _held[key] = symbol;
      commitSourceValues(_source, {position: true, symbol: true});
    } else if (event is KeyUpEvent && _held.remove(key) != null) {
      commitSourceValues(_source, {
        position: false,
        symbol: _held.containsValue(symbol),
      });
    }
    return result;
  }

  void clear() {
    _held.clear();
    _source.clear();
  }

  void dispose() {
    removeInputResetListener(controller, _onReset);
    _disposed = true;
    _held.clear();
    _source.close();
  }
}
