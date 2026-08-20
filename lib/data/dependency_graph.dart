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

  /// Tasks blocked from being marked done because an ancestor is incomplete.
  ///
  /// Blocking is transitive: on a line A → B → C, only the top incomplete
  /// task may be completed. If A is undone while B is still done, C stays
  /// blocked until every ancestor is complete again.
  static Set<String> blockedTaskIds({
    required Iterable<Task> tasks,
    required List<TaskDependency> dependencies,
  }) {
    final incomplete = {
      for (final t in tasks)
        if (!t.isCompleted) t.id,
    };
    if (incomplete.isEmpty || dependencies.isEmpty) return {};

    final outgoing = <String, List<String>>{};
    for (final dep in dependencies) {
      outgoing.putIfAbsent(dep.fromTaskId, () => []).add(dep.toTaskId);
    }

    final blocked = <String>{};
    final stack = <String>[...incomplete];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      for (final childId in outgoing[current] ?? const <String>[]) {
        if (blocked.add(childId)) {
          stack.add(childId);
        }
      }
    }
    return blocked;
  }
}
