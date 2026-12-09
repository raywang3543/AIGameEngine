import 'package:flutter/widgets.dart';

import '../input_controller.dart';
import 'touch_control.dart';

class VirtualJoystick extends TouchControl {
  /// [radius] is the travel distance from the center to full input strength.
  VirtualJoystick({
    super.key,
    required super.controller,
    required super.id,
    required super.control,
    required this.radius,
    super.enabled = true,
  }) : super(expected: ControlKind.vector) {
    if (!radius.isFinite || radius <= 0) {
      throw ArgumentError.value(radius, 'radius');
    }
  }
  final double radius;
  @override
  State<VirtualJoystick> createState() => _VirtualJoystickState();
}

class _VirtualJoystickState extends TouchControlState<VirtualJoystick> {
  Offset axis = Offset.zero;
  @override
  void write(PointerEvent event) {
    final center = widget.radius * 1.45;
    final delta =
        (event.localPosition - Offset(center, center)) / widget.radius;
    setState(() => axis = delta.distance > 1 ? delta / delta.distance : delta);
    source.setVector(widget.control, InputVector(axis.dx, -axis.dy));
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.radius;
    return Semantics(
      label: '虚拟摇杆',
      child: listen(
        Opacity(
          opacity: widget.enabled ? 1 : .45,
          child: Container(
            width: 2.9 * r,
            height: 2.9 * r,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xE6273541),
              border: Border.all(color: const Color(0xFF566B7B)),
            ),
            child: Center(
              child: Transform.translate(
                offset: pointer == null ? Offset.zero : axis * r,
                child: Container(
                  width: .85 * r,
                  height: .85 * r,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF9CDEBF),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
