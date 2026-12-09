part of 'input_controller.dart';

enum DeviceKind { keyboard, touch, gamepad }

enum ControlKind { button, axis, vector }

final class InputControl {
  InputControl(this.device, this.kind, String path)
    : path = _validId(path, 'path');
  final DeviceKind device;
  final ControlKind kind;
  final String path;
  @override
  bool operator ==(Object other) =>
      other is InputControl &&
      device == other.device &&
      kind == other.kind &&
      path == other.path;
  @override
  int get hashCode => Object.hash(device, kind, path);
}

final class InputVector {
  InputVector(this.x, this.y) {
    if (!x.isFinite || !y.isFinite) {
      throw ArgumentError('Input vector must be finite');
    }
  }
  const InputVector.zero() : x = 0, y = 0;
  final double x, y;
  double get magnitude => math.sqrt(x * x + y * y);
  InputVector _limited() {
    // Scale first so even near-max finite components can be normalized.
    final scale = math.max(x.abs(), y.abs());
    if (scale <= 1 && magnitude <= 1) return this;
    final sx = x / scale, sy = y / scale;
    final length = math.sqrt(sx * sx + sy * sy);
    return InputVector(sx / length, sy / length);
  }

  @override
  bool operator ==(Object other) =>
      other is InputVector && x == other.x && y == other.y;
  @override
  int get hashCode => Object.hash(x, y);
}
