import '../input_controller.dart';
import 'gamepad_adapter.dart';

GamepadAdapter createAdapter(InputController controller) => _Unsupported();

class _Unsupported implements GamepadAdapter {
  @override
  GamepadStatus get status => GamepadStatus.unsupported;
  @override
  void poll() {}
  @override
  void reset() {}
  @override
  void dispose() {}
}
