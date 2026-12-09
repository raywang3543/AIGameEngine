import 'dart:convert';

import 'package:behavior_tree/behavior_tree.dart';

import 'game_behavior_tree.dart';

part 'behavior3_nodes.dart';

/// Creates a fresh node for one agent from an exported node definition.
typedef Behavior3NodeFactory = BaseNode Function(Behavior3NodeContext node);

/// Data and children passed to a registered node factory.
final class Behavior3NodeContext {
  Behavior3NodeContext._(_NodeSpec spec, this.children, this.blackboard)
    : id = spec.id,
      name = spec.name,
      properties = spec.properties;

  final String id;
  final String name;
  final Map<String, Object?> properties;
  final List<BaseNode> children;
  final Blackboard blackboard;
}

/// An immutable tree definition from a Behavior3 editor JSON export.
final class Behavior3TreeDefinition {
  Behavior3TreeDefinition._(this._nodes);

  /// Selects a tree from a single-tree or project export. A multi-tree project
  /// uses its saved selection unless [treeId] is explicitly provided.
  factory Behavior3TreeDefinition.parse(String json, {String? treeId}) {
    final document = _object(jsonDecode(json, reviver: _freeze), 'Export');
    final tree = _selectTree(document, treeId);
    final templates = <String, _NodeTemplate>{
      ..._templates(document['custom_nodes']),
      if (!identical(tree, document)) ..._templates(tree['custom_nodes']),
    };
    final nodes = _object(tree['nodes'], 'Tree nodes');
    final root = _string(tree['root'], 'Tree root');
    return Behavior3TreeDefinition._(_orderNodes(root, nodes, templates));
  }

  /// Reads a JSON file using an asset bundle, HTTP client, or other text loader.
  static Future<Behavior3TreeDefinition> load(
    String path, {
    required Future<String> Function(String path) readText,
    String? treeId,
  }) async =>
      Behavior3TreeDefinition.parse(await readText(path), treeId: treeId);

  final List<_NodeSpec> _nodes;

  /// Creates independent nodes and execution state for one agent.
  ///
  /// [customNodes] are keyed by the exported node `name`. Each factory should
  /// create a fresh node. Timed nodes use the monotonic [elapsed] clock, or a
  /// stopwatch by default. Supply a game clock to pause time with gameplay.
  GameBehaviorTree instantiate({
    Map<String, Behavior3NodeFactory> customNodes = const {},
    Blackboard? blackboard,
    Duration Function()? elapsed,
  }) {
    final memory = blackboard ?? Blackboard();
    final stopwatch = elapsed == null ? (Stopwatch()..start()) : null;
    final execution = _Execution(elapsed ?? () => stopwatch!.elapsed);
    final created = <String, _TrackedNode>{};
    final instances = Set<BaseNode>.identity();
    for (final spec in _nodes) {
      final children = List<BaseNode>.unmodifiable(
        spec.children.map((id) => created[id]!),
      );
      final context = Behavior3NodeContext._(spec, children, memory);
      final factory = customNodes[spec.name];
      final node = factory == null
          ? _createBuiltIn(context, execution.elapsed)
          : factory(context);
      if (node is _TrackedNode || !instances.add(node)) {
        throw StateError('Node "${spec.id}" needs a fresh runtime node.');
      }
      created[spec.id] = _TrackedNode(node, execution);
    }
    return GameBehaviorTree(
      root: _ImportedRoot(created[_nodes.last.id]!, execution),
      blackboard: memory,
    );
  }
}

typedef _NodeSpec = ({
  String id,
  String name,
  Map<String, Object?> properties,
  List<String> children,
});

typedef _NodeTemplate = ({String kind, Map<String, Object?> properties});

Object? _freeze(Object? key, Object? value) => switch (value) {
  Map<String, Object?> value => Map<String, Object?>.unmodifiable(value),
  List<Object?> value => List<Object?>.unmodifiable(value),
  _ => value,
};

Map<String, Object?> _object(Object? value, String label) {
  if (value is Map<String, Object?>) return value;
  throw FormatException('$label must be an object.');
}

String _string(Object? value, String label) {
  if (value is String && value.trim().isNotEmpty) return value;
  throw FormatException('$label must be a non-empty string.');
}

Map<String, Object?> _selectTree(Map<String, Object?> document, String? id) {
  if (!document.containsKey('trees') && document['scope'] != 'project') {
    if (id == null || id == document['id']) return document;
    throw FormatException('Tree "$id" is absent from the export.');
  }
  final entries = document['trees'];
  if (entries is! List<Object?> || entries.isEmpty) {
    throw const FormatException('Project must contain at least one tree.');
  }
  final trees = entries.map((entry) => _object(entry, 'Project tree')).toList();
  if (id == null && trees.length == 1) return trees.single;
  final selection = id ?? document['selectedTree'];
  if (selection is! String) {
    throw const FormatException(
      'Specify a treeId for this multi-tree project.',
    );
  }
  final matches = trees.where((tree) => tree['id'] == selection);
  if (matches.length != 1) {
    throw FormatException('Tree "$selection" must occur exactly once.');
  }
  return matches.single;
}

Map<String, _NodeTemplate> _templates(Object? value) {
  if (value == null) return {};
  if (value is! List<Object?>) {
    throw const FormatException('custom_nodes must be an array.');
  }
  final result = <String, _NodeTemplate>{};
  for (final entry in value) {
    final template = _object(entry, 'Custom node template');
    final name = _string(template['name'], 'Custom node name');
    final kind = template['category'] ?? 'action';
    if (kind is! String ||
        !const {
          'action',
          'condition',
          'composite',
          'decorator',
        }.contains(kind)) {
      throw FormatException(
        'Custom node "$name" has invalid category "$kind".',
      );
    }
    if (result.containsKey(name)) {
      throw FormatException('Duplicate custom node template "$name".');
    }
    result[name] = (
      kind: kind,
      properties: _properties(template['properties'], 'Properties of "$name"'),
    );
  }
  return result;
}

List<_NodeSpec> _orderNodes(
  String root,
  Map<String, Object?> nodes,
  Map<String, _NodeTemplate> templates,
) {
  final ordered = <_NodeSpec>[];
  final pending = <Object>[root];
  final path = <String>{};
  final seen = <String>{};
  while (pending.isNotEmpty) {
    final next = pending.removeLast();
    if (next is _NodeSpec) {
      path.remove(next.id);
      ordered.add(next);
      continue;
    }
    final id = next as String;
    if (!path.add(id)) throw FormatException('Cycle through node "$id".');
    if (!seen.add(id)) {
      throw FormatException('Node "$id" is referenced more than once.');
    }
    if (!nodes.containsKey(id)) throw FormatException('Missing node "$id".');
    final spec = _readNode(id, _object(nodes[id], 'Node "$id"'), templates);
    pending.add(spec);
    pending.addAll(spec.children.reversed);
  }
  return ordered;
}

_NodeSpec _readNode(
  String id,
  Map<String, Object?> node,
  Map<String, _NodeTemplate> templates,
) {
  final name = _string(node['name'], 'Name of node "$id"');
  final template = templates[name];
  final links = node['children'];
  final link = node['child'];
  if (links != null && (links is! List<Object?> || link != null)) {
    throw FormatException(
      'Node "$id" must use either a children array or child.',
    );
  }
  final children = switch (links) {
    List<Object?> links => [
      for (final value in links) _string(value, 'Child of "$id"'),
    ],
    _ when link != null => [_string(link, 'Child of "$id"')],
    _ => const <String>[],
  };
  final kind = _builtInKinds[name] ?? template?.kind;
  if (kind == 'decorator' && children.length != 1) {
    throw FormatException('Decorator "$id" ($name) needs exactly one child.');
  }
  if ((kind == 'action' || kind == 'condition') && children.isNotEmpty) {
    throw FormatException('Leaf "$id" ($name) cannot have children.');
  }
  return (
    id: id,
    name: name,
    properties: Map.unmodifiable({
      ...?template?.properties,
      ..._properties(node['properties'], 'Properties of node "$id"'),
    }),
    children: children,
  );
}

Map<String, Object?> _properties(Object? value, String label) =>
    value == null ? const {} : _object(value, label);
