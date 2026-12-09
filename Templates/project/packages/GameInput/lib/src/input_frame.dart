part of 'input_controller.dart';

final class ButtonFrame {
  const ButtonFrame._(this.held, this.pressCount, this.releaseCount);
  final bool held;
  final int pressCount, releaseCount;
}

final class InputFrame {
  InputFrame._(
    this.number,
    this.mapId,
    this._known,
    Map<InputAction, Object> values,
  ) : _values = Map.unmodifiable(values);
  final int number;
  final String mapId;
  final Set<InputAction> _known;
  final Map<InputAction, Object> _values;
  T _read<T>(InputAction action, T fallback) {
    if (!_known.contains(action)) {
      throw ArgumentError('Unknown action: ${action.id}');
    }
    return (_values[action] as T?) ?? fallback;
  }

  ButtonFrame button(ButtonAction action) =>
      _read(action, const ButtonFrame._(false, 0, 0));
  double axis(AxisAction action) => _read(action, 0.0);
  InputVector vector(VectorAction action) =>
      _read(action, const InputVector.zero());
}
