import 'models/models.dart';

/// Helpers for directed task dependencies (father → child).
abstract final class DependencyGraph {
  /// True if adding [fromId] → [toId] would create a cycle.
  /// Child depends on father: edge direction is father → child.
  static bool wouldCreateCycle({
    required String fromId,
    required String toId,
    required List<TaskDependency> dependencies,
  }) {
    if (fromId == toId) return true;

    final outgoing = <String, List<String>>{};
    for (final dep in dependencies) {
      outgoing.putIfAbsent(dep.fromTaskId, () => []).add(dep.toTaskId);
    }

    // Path from prospective child to father => cycle once father→child is added.
    final stack = <String>[toId];
    final seen = <String>{};
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (current == fromId) return true;
      if (!seen.add(current)) continue;
      stack.addAll(outgoing[current] ?? const []);
    }
    return false;
  }

  static bool alreadyLinked({
    required String fromId,
    required String toId,
    required List<TaskDependency> dependencies,
  }) {
    return dependencies.any(
      (d) => d.fromTaskId == fromId && d.toTaskId == toId,
    );
  }
}
