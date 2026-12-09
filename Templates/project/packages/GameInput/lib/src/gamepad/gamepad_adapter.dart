import '../input_controller.dart';
import 'gamepad_adapter_stub.dart'
    if (dart.library.js_interop) 'gamepad_adapter_web.dart'
    as platform;

enum GamepadStatus { unsupported, awaitingInput, connected, blocked }

abstract interface class GamepadAdapter {
  GamepadStatus get status;
  void poll();
  void reset();
  void dispose();
}

GamepadAdapter createGamepadAdapter(InputController controller) =>
    platform.createAdapter(controller);
