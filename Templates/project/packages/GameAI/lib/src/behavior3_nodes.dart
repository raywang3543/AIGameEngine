part of 'behavior3_tree.dart';

const _maxSafeInteger = 0x1fffffffffffff;

const _builtInKinds = {
  'Sequence': 'composite',
  'Priority': 'composite',
  'MemSequence': 'composite',
  'MemPriority': 'composite',
  'Inverter': 'decorator',
  'Limiter': 'decorator',
  'MaxTime': 'decorator',
  'Repeater': 'decorator',
  'RepeatUntilFailure': 'decorator',
  'RepeatUntilSuccess': 'decorator',
  'Succeeder': 'action',
  'Failer': 'action',
  'Runner': 'action',
  'Wait': 'action',
  'Error': 'action',
};

BaseNode _createBuiltIn(
  Behavior3NodeContext node,
  Duration Function() elapsed,
) {
  return switch (node.name) {
    'Sequence' => Sequence(children: node.children),
    'Priority' => Selector(children: node.children),
    'MemSequence' => _MemoryComposite(node.children, NodeStatus.success),
    'MemPriority' => _MemoryComposite(node.children, NodeStatus.failure),
    'Inverter' => Inverter(node.children.single),
    'Limiter' => _ActivationLimiter(
      node.children.single,
      _integer(node, 'maxLoop', fallback: 1, minimum: 1),
    ),
    'MaxTime' => _Timeout(
      node.children.single,
      elapsed,
      _milliseconds(node, 'maxTime'),
    ),
    'Repeater' || 'RepeatUntilFailure' || 'RepeatUntilSuccess' => _Repeat(
      node.children.single,
      _integer(node, 'maxLoop', fallback: -1, minimum: -1),
      switch (node.name) {
        'RepeatUntilFailure' => NodeStatus.failure,
        'RepeatUntilSuccess' => NodeStatus.success,
        _ => null,
      },
    ),
    'Succeeder' => Task(() => NodeStatus.success),
    'Failer' => Task(() => NodeStatus.failure),
    'Runner' => Task(() => NodeStatus.running),
    'Wait' => _Wait(elapsed, _milliseconds(node, 'milliseconds')),
    'Error' => Task(() => throw StateError('Behavior3 Error at "${node.id}".')),
    _ => throw FormatException(
      'Node "${node.id}" (${node.name}) has no registered factory.',
    ),
  };
}

int _integer(
  Behavior3NodeContext node,
  String property, {
  required int fallback,
  required int minimum,
}) {
  final value = node.properties[property] ?? fallback;
  if (value is num && value >= minimum && value <= _maxSafeInteger) {
    final integer = value.toInt();
    if (integer == value) return integer;
  }
  throw FormatException(
    'Node "${node.id}" (${node.name}) needs integer $property >= $minimum.',
  );
}

Duration _milliseconds(Behavior3NodeContext node, String property) {
  final value = node.properties[property] ?? 0;
  if (value is num && value.isFinite && value >= 0) {
    final micros = value * Duration.microsecondsPerMillisecond;
    if (micros <= _maxSafeInteger) {
      return Duration(microseconds: micros.round());
    }
  }
  throw FormatException(
    'Node "${node.id}" (${node.name}) needs a valid non-negative $property.',
  );
}

final class _Execution {
  _Execution(this.elapsed);

  final Duration Function() elapsed;
  int frame = 0;
}

final class _ImportedRoot extends _ChildNode {
  _ImportedRoot(super.child, this.execution);

  final _Execution execution;

  @override
  void tick() {
    execution.frame++;
    child.tick();
    status = child.status;
  }
}

// Reactive parents may stop visiting a running branch. Restart it on re-entry.
final class _TrackedNode extends _ChildNode {
  _TrackedNode(super.child, this.execution);

  final _Execution execution;
  int? _lastFrame;

  @override
  void tick() {
    final frame = execution.frame;
    final lastFrame = _lastFrame;
    if (lastFrame != null &&
        frame - lastFrame > 1 &&
        status == NodeStatus.running) {
      child.reset();
    }
    _lastFrame = frame;
    child.tick();
    status = child.status;
  }

  @override
  void reset() {
    _lastFrame = null;
    super.reset();
  }
}

abstract class _ChildNode extends BaseNode {
  _ChildNode(this.child) {
    setParent(child);
  }

  final BaseNode child;

  @override
  void reset() {
    child.reset();
    super.reset();
  }
}

final class _MemoryComposite extends BaseNode {
  _MemoryComposite(this.children, this.advanceOn) {
    children.forEach(setParent);
  }

  final List<BaseNode> children;
  final NodeStatus advanceOn;
  int _index = 0;

  @override
  void tick() {
    while (_index < children.length) {
      final child = children[_index];
      child.tick();
      if (child.status != advanceOn) {
        status = child.status;
        if (status != NodeStatus.running) _index = 0;
        return;
      }
      _index++;
    }
    status = advanceOn;
    _index = 0;
  }

  @override
  void reset() {
    _index = 0;
    for (final child in children) {
      child.reset();
    }
    super.reset();
  }
}

final class _Wait extends BaseNode {
  _Wait(this.elapsed, this.duration);

  final Duration Function() elapsed;
  final Duration duration;
  Duration? _start;

  @override
  void tick() {
    final now = elapsed();
    _start ??= now;
    if (now - _start! < duration) {
      status = NodeStatus.running;
      return;
    }
    _start = null;
    status = NodeStatus.success;
  }

  @override
  void reset() {
    _start = null;
    super.reset();
  }
}

final class _Timeout extends _ChildNode {
  _Timeout(super.child, this.elapsed, this.duration);

  final Duration Function() elapsed;
  final Duration duration;
  Duration? _start;

  @override
  void tick() {
    final now = elapsed();
    _start ??= now;
    if (now - _start! > duration) {
      child.reset();
      status = NodeStatus.failure;
    } else {
      child.tick();
      status = child.status;
    }
    if (status != NodeStatus.running) _start = null;
  }

  @override
  void reset() {
    _start = null;
    super.reset();
  }
}

final class _ActivationLimiter extends _ChildNode {
  _ActivationLimiter(super.child, this.limit);

  final int limit;
  int _completed = 0;

  @override
  void tick() {
    if (_completed >= limit) {
      status = NodeStatus.failure;
      return;
    }
    child.tick();
    status = child.status;
    if (status == NodeStatus.success || status == NodeStatus.failure) {
      _completed++;
    }
  }

  @override
  void reset() {
    _completed = 0;
    super.reset();
  }
}

final class _Repeat extends _ChildNode {
  _Repeat(super.child, this.limit, this.stopOn);

  final int limit;
  final NodeStatus? stopOn;
  int _completed = 0;

  @override
  void tick() {
    if (limit == 0) {
      status = stopOn == null ? NodeStatus.success : NodeStatus.failure;
      return;
    }
    child.tick();
    status = child.status;
    if (status != NodeStatus.success && status != NodeStatus.failure) return;

    _completed++;
    if (status == stopOn || _completed == limit) {
      _completed = 0;
      return;
    }
    child.reset();
    status = NodeStatus.running;
  }

  @override
  void reset() {
    _completed = 0;
    super.reset();
  }
}
