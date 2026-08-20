import 'models/models.dart';

/// Result of linking or reversing a dependency.
enum LinkResult {
  ok,
  duplicateOrCycle,
  dueDateConflict,
}

/// Bounds for a task's due date given its dependency chain.
class DueDateBounds {
  const DueDateBounds({
    this.earliest,
    this.latest,
    this.earliestFrom,
    this.latestFrom,
  });

  /// Max due date among ancestors (parent must finish first).
  final DateTime? earliest;

  /// Min due date among descendants (child cannot finish before this task).
  final DateTime? latest;

  /// Ancestor that supplies [earliest].
  final Task? earliestFrom;

  /// Descendant that supplies [latest].
  final Task? latestFrom;

  bool get hasBound => earliest != null || latest != null;

  /// True when [dueAt] falls outside [earliest]..[latest] (inclusive).
  bool isViolatedBy(DateTime? dueAt) {
    if (dueAt == null) return false;
    if (earliest != null && dueAt.isBefore(earliest!)) return true;
    if (latest != null && dueAt.isAfter(latest!)) return true;
    return false;
  }

  /// Clamps [dueAt] into the allowed window.
  DateTime clamp(DateTime dueAt) {
    var result = dueAt;
    if (earliest != null && result.isBefore(earliest!)) {
      result = earliest!;
    }
    if (latest != null && result.isAfter(latest!)) {
      result = latest!;
    }
    return result;
  }
}

/// Due-date ordering along the dependency graph (father → child).
///
/// Rule: parent due ≤ child due, applied transitively.
abstract final class DueDateConstraints {
  /// All ancestors of [taskId] (tasks that must finish before it).
  static Set<String> ancestorIds({
    required String taskId,
    required List<TaskDependency> dependencies,
  }) {
    final incoming = <String, List<String>>{};
    for (final dep in dependencies) {
      incoming.putIfAbsent(dep.toTaskId, () => []).add(dep.fromTaskId);
    }

    final result = <String>{};
    final stack = <String>[...(incoming[taskId] ?? const [])];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (!result.add(current)) continue;
      stack.addAll(incoming[current] ?? const []);
    }
    return result;
  }

  /// All descendants of [taskId] (tasks that wait on it).
  static Set<String> descendantIds({
    required String taskId,
    required List<TaskDependency> dependencies,
  }) {
    final outgoing = <String, List<String>>{};
    for (final dep in dependencies) {
      outgoing.putIfAbsent(dep.fromTaskId, () => []).add(dep.toTaskId);
    }

    final result = <String>{};
    final stack = <String>[...(outgoing[taskId] ?? const [])];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (!result.add(current)) continue;
      stack.addAll(outgoing[current] ?? const []);
    }
    return result;
  }

  /// Allowed due-date window for [taskId].
  ///
  /// [extraAncestorIds] treats additional tasks as ancestors (e.g. a parent
  /// being linked on create before the edge exists).
  static DueDateBounds dueDateBounds({
    required String taskId,
    required List<Task> tasks,
    required List<TaskDependency> dependencies,
    Set<String> extraAncestorIds = const {},
  }) {
    final byId = {for (final t in tasks) t.id: t};
    final ancestors = {
      ...ancestorIds(taskId: taskId, dependencies: dependencies),
      ...extraAncestorIds,
      // Include transitive ancestors of each extra parent.
      for (final extra in extraAncestorIds)
        ...ancestorIds(taskId: extra, dependencies: dependencies),
    };
    final descendants = descendantIds(
      taskId: taskId,
      dependencies: dependencies,
    );

    Task? earliestFrom;
    DateTime? earliest;
    for (final id in ancestors) {
      final task = byId[id];
      final due = task?.dueAt;
      if (due == null) continue;
      if (earliest == null || due.isAfter(earliest)) {
        earliest = due;
        earliestFrom = task;
      }
    }

    Task? latestFrom;
    DateTime? latest;
    for (final id in descendants) {
      final task = byId[id];
      final due = task?.dueAt;
      if (due == null) continue;
      if (latest == null || due.isBefore(latest)) {
        latest = due;
        latestFrom = task;
      }
    }

    return DueDateBounds(
      earliest: earliest,
      latest: latest,
      earliestFrom: earliestFrom,
      latestFrom: latestFrom,
    );
  }

  /// Max due among [taskId] and its ancestors (tasks with a due date only).
  static DateTime? maxDueAmongSelfAndAncestors({
    required String taskId,
    required Map<String, Task> byId,
    required List<TaskDependency> dependencies,
  }) {
    DateTime? maxDue;
    final ids = {
      taskId,
      ...ancestorIds(taskId: taskId, dependencies: dependencies),
    };
    for (final id in ids) {
      final due = byId[id]?.dueAt;
      if (due == null) continue;
      if (maxDue == null || due.isAfter(maxDue)) {
        maxDue = due;
      }
    }
    return maxDue;
  }

  /// Min due among [taskId] and its descendants (tasks with a due date only).
  static DateTime? minDueAmongSelfAndDescendants({
    required String taskId,
    required Map<String, Task> byId,
    required List<TaskDependency> dependencies,
  }) {
    DateTime? minDue;
    final ids = {
      taskId,
      ...descendantIds(taskId: taskId, dependencies: dependencies),
    };
    for (final id in ids) {
      final due = byId[id]?.dueAt;
      if (due == null) continue;
      if (minDue == null || due.isBefore(minDue)) {
        minDue = due;
      }
    }
    return minDue;
  }

  /// True if linking [fromId] → [toId] would violate parent due ≤ child due.
  static bool dueDatesConflictForLink({
    required String fromId,
    required String toId,
    required List<Task> tasks,
    required List<TaskDependency> dependencies,
  }) {
    final byId = {for (final t in tasks) t.id: t};
    final maxFrom = maxDueAmongSelfAndAncestors(
      taskId: fromId,
      byId: byId,
      dependencies: dependencies,
    );
    final minTo = minDueAmongSelfAndDescendants(
      taskId: toId,
      byId: byId,
      dependencies: dependencies,
    );
    if (maxFrom == null || minTo == null) return false;
    return maxFrom.isAfter(minTo);
  }
}
