part of 'input_controller.dart';

String _validId(String value, String name) {
  if (value.trim().isEmpty) throw ArgumentError.value(value, name, 'Empty ID');
  return value;
}

sealed class InputAction {
  InputAction(String id) : id = _validId(id, 'action');
  final String id;
}

final class ButtonAction extends InputAction {
  ButtonAction(super.id);
}

final class AxisAction extends InputAction {
  AxisAction(super.id);
}

final class VectorAction extends InputAction {
  VectorAction(super.id);
}

final class ActionMap {
  ActionMap(
    String id,
    Iterable<InputAction> actions,
    Iterable<InputBinding> bindings,
  ) : id = _validId(id, 'map'),
      actions = List.unmodifiable(actions),
      bindings = List.unmodifiable(bindings) {
    final ids = <String>{};
    for (final action in this.actions) {
      if (!ids.add(action.id)) {
        throw ArgumentError('Duplicate action: ${action.id}');
      }
    }
    for (final binding in this.bindings) {
      if (!this.actions.contains(binding.action)) {
        throw ArgumentError('Unknown action in $id: ${binding.action.id}');
      }
      _byAction.putIfAbsent(binding.action, () => []).add(binding);
      for (final control in binding.controls) {
        _affected.putIfAbsent(control, () => {}).add(binding.action);
      }
    }
  }
  final String id;
  final List<InputAction> actions;
  final List<InputBinding> bindings;
  final _affected = <InputControl, Set<InputAction>>{};
  final _byAction = <InputAction, List<InputBinding>>{};
}
