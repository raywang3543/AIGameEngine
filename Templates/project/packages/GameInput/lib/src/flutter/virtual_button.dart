import 'package:flutter/widgets.dart';

import '../input_controller.dart';
import 'touch_control.dart';

class VirtualButton extends TouchControl {
  VirtualButton({
    super.key,
    required super.controller,
    required super.id,
    required super.control,
    required this.child,
    super.enabled = true,
  }) : super(expected: ControlKind.button);
  final Widget child;
  @override
  State<VirtualButton> createState() => _VirtualButtonState();
}

class _VirtualButtonState extends TouchControlState<VirtualButton> {
  @override
  void write(PointerEvent event) => source.setButton(widget.control, true);
  @override
  Widget build(BuildContext context) => listen(
    Opacity(
      opacity: !widget.enabled
          ? .45
          : pointer == null
          ? 1
          : .75,
      child: widget.child,
    ),
  );
}
