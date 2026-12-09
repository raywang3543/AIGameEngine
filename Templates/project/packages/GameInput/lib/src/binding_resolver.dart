part of 'input_controller.dart';

double _remap(double strength, double zone) =>
    strength <= zone ? 0 : (strength - zone) / (1 - zone);

Object _resolve(InputBinding binding, InputSource source) {
  final controls = binding.controls;
  Object? read(int i) => source._blocked.contains(controls[i])
      ? null
      : source._values[controls[i]];
  double digital(int i) => read(i) == true ? 1 : 0;
  switch (binding._kind) {
    case _BindingKind.button:
      return read(0) == true;
    case _BindingKind.axisButton:
      if (source._blocked.contains(controls.first)) return false;
      final raw = (read(0) as double?) ?? 0.0;
      if (raw >= binding._press) source._latched.add(binding);
      if (raw <= binding._release) source._latched.remove(binding);
      return source._latched.contains(binding);
    case _BindingKind.axis:
    case _BindingKind.compositeAxis:
      final raw = binding._kind == _BindingKind.axis
          ? (read(0) as double?) ?? 0.0
          : digital(1) - digital(0);
      final opts = binding._axis!;
      return raw.sign *
          _remap(raw.abs(), opts.deadZone) *
          (opts.invert ? -1 : 1);
    case _BindingKind.vector:
    case _BindingKind.compositeVector:
      final raw = binding._kind == _BindingKind.vector
          ? (read(0) as InputVector?) ?? const InputVector.zero()
          : InputVector(
              digital(3) - digital(2),
              digital(0) - digital(1),
            )._limited();
      final opts = binding._vector!;
      final length = raw.magnitude;
      if (length <= opts.deadZone) return const InputVector.zero();
      final scale = _remap(length.clamp(0, 1), opts.deadZone) / length;
      return InputVector(
        raw.x * scale * (opts.invertX ? -1 : 1),
        raw.y * scale * (opts.invertY ? -1 : 1),
      );
  }
}
