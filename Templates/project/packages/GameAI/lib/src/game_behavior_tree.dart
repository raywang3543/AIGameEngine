import 'package:behavior_tree/behavior_tree.dart';

/// Runs one agent's behavior tree from the host game's update loop.
///
/// Build a fresh root and child nodes for each agent. Nodes hold mutable
/// execution state and receive this tree's [blackboard] through the root.
final class GameBehaviorTree implements BlackboardProvider {
  GameBehaviorTree({required this._root, Blackboard? blackboard})
    : blackboard = blackboard ?? Blackboard() {
    _root.blackboardProvider = this;
  }

  final BaseNode _root;

  @override
  final Blackboard blackboard;

  /// The root node's last reported status.
  NodeStatus get status => _root.status;

  /// Advances the tree once and returns the resulting root status.
  NodeStatus tick() {
    _root.tick();
    return _root.status;
  }

  /// Resets execution state while retaining [blackboard] values.
  ///
  /// Wait for pending [AsyncTask] callbacks to finish before resetting.
  void reset() => _root.reset();
}
