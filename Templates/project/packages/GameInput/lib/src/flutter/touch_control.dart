import 'package:flutter/widgets.dart';

import '../input_controller.dart';

abstract class TouchControl extends StatefulWidget {
  TouchControl({
    super.key,
    required this.controller,
    required this.id,
    required this.control,
    required this.enabled,
    required ControlKind expected,
  }) {
    if (control.device != DeviceKind.touch || control.kind != expected) {
      throw ArgumentError.value(
        control.path,
        'control',
        'Expected touch/$expected',
      );
    }
  }
  final InputController controller;
  final String id;
  final InputControl control;
  final bool enabled;
}

abstract class TouchControlState<T extends TouchControl> extends State<T> {
  late InputSource source;
  int? pointer;
  void _attach() {
    source = widget.controller.openSource(DeviceKind.touch, widget.id);
    addInputResetListener(widget.controller, resetPointer);
  }

  @override
  void initState() {
    super.initState();
    _attach();
  }

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.id != widget.id ||
        oldWidget.control != widget.control) {
      removeInputResetListener(oldWidget.controller, resetPointer);
      source.close();
      pointer = null;
      _attach();
    } else if (!widget.enabled) {
      resetPointer();
    }
  }

  void resetPointer() {
    if (pointer == null) return;
    setState(() => pointer = null);
    source.clear();
  }

  void write(PointerEvent event);
  Widget listen(Widget child) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (event) {
      if (!widget.enabled || widget.controller.isSuspended || pointer != null) {
        return;
      }
      setState(() => pointer = event.pointer);
      write(event);
    },
    onPointerMove: (event) {
      if (pointer == event.pointer) write(event);
    },
    onPointerCancel: _end,
    onPointerUp: _end,
    child: child,
  );
  void _end(PointerEvent event) {
    if (pointer == event.pointer) resetPointer();
  }

  @override
  void dispose() {
    // Flutter retains the original hit-test path until the pointer ends.
    pointer = null;
    removeInputResetListener(widget.controller, resetPointer);
    source.close();
    super.dispose();
  }
}
