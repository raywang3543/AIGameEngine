part of 'input_controller.dart';

double _deadZone(double value) {
  if (!value.isFinite || value < 0 || value >= 1) {
    throw ArgumentError.value(value, 'deadZone');
  }
  return value;
}

final class AxisOptions {
  AxisOptions({double deadZone = 0, this.invert = false})
    : deadZone = _deadZone(deadZone);
  final double deadZone;
  final bool invert;
}

final class VectorOptions {
  VectorOptions({
    double deadZone = 0,
    this.invertX = false,
    this.invertY = false,
  }) : deadZone = _deadZone(deadZone);
  final double deadZone;
  final bool invertX, invertY;
}

enum _BindingKind {
  button,
  axisButton,
  axis,
  compositeAxis,
  vector,
  compositeVector,
}

final class InputBinding {
  InputBinding._(
    this.action,
    this._kind,
    List<InputControl> operands,
    ControlKind expected, {
    AxisOptions? axisOptions,
    VectorOptions? vectorOptions,
    this._press = 1,
    this._release = 0,
  }) : controls = List.unmodifiable(operands),
       _axis = axisOptions,
       _vector = vectorOptions {
    for (final control in operands) {
      if (control.kind != expected || control.device != operands.first.device) {
        throw ArgumentError(
          'Invalid control ${control.path} for ${action.id} ($_kind)',
        );
      }
    }
    if (!_press.isFinite ||
        !_release.isFinite ||
        _release < 0 ||
        _press > 1 ||
        _release >= _press) {
      throw ArgumentError(
        'Expected 0 <= releaseThreshold < pressThreshold <= 1',
      );
    }
  }
  InputBinding.button(ButtonAction action, InputControl control)
    : this._(action, _BindingKind.button, [control], ControlKind.button);
  InputBinding.axisButton(
    ButtonAction action,
    InputControl control,
    double pressThreshold,
    double releaseThreshold,
  ) : this._(
        action,
        _BindingKind.axisButton,
        [control],
        ControlKind.axis,
        press: pressThreshold,
        release: releaseThreshold,
      );
  InputBinding.axis(
    AxisAction action,
    InputControl control, [
    AxisOptions? options,
  ]) : this._(
         action,
         _BindingKind.axis,
         [control],
         ControlKind.axis,
         axisOptions: options ?? AxisOptions(),
       );
  InputBinding.compositeAxis(
    AxisAction action,
    InputControl negative,
    InputControl positive, [
    AxisOptions? options,
  ]) : this._(
         action,
         _BindingKind.compositeAxis,
         [negative, positive],
         ControlKind.button,
         axisOptions: options ?? AxisOptions(),
       );
  InputBinding.vector(
    VectorAction action,
    InputControl control, [
    VectorOptions? options,
  ]) : this._(
         action,
         _BindingKind.vector,
         [control],
         ControlKind.vector,
         vectorOptions: options ?? VectorOptions(),
       );
  InputBinding.compositeVector(
    VectorAction action,
    InputControl up,
    InputControl down,
    InputControl left,
    InputControl right, [
    VectorOptions? options,
  ]) : this._(
         action,
         _BindingKind.compositeVector,
         [up, down, left, right],
         ControlKind.button,
         vectorOptions: options ?? VectorOptions(),
       );
  final InputAction action;
  final List<InputControl> controls;
  final _BindingKind _kind;
  final double _press, _release;
  final AxisOptions? _axis;
  final VectorOptions? _vector;
}
