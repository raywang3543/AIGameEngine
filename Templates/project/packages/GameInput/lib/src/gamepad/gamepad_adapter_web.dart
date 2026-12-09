import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../input_controller.dart';
import 'gamepad_adapter.dart';
import 'standard_gamepads.dart';

GamepadAdapter createAdapter(InputController controller) =>
    SampledGamepads(controller, _readPads);

List<PadSample>? _readPads() {
  final navigator = web.window.navigator;
  if (!navigator.getProperty<JSAny?>('getGamepads'.toJS).isA<JSFunction>()) {
    return null;
  }
  return [
    for (final pad in navigator.getGamepads().toDart)
      if (pad != null && pad.connected)
        PadSample(
          pad.index,
          pad.id,
          pad.mapping,
          [for (final axis in pad.axes.toDart) axis.toDartDouble],
          [
            for (final b in pad.buttons.toDart)
              (pressed: b.pressed, value: b.value),
          ],
        ),
  ];
}
