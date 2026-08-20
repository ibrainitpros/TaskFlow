import 'models/models.dart';

abstract final class TaskFilters {
  static DateTime startOfDay(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static bool isDueToday(DateTime? due, DateTime now) {
    if (due == null) return false;
    final start = startOfDay(now);
    final end = start.add(const Duration(days: 1));
    return !due.isBefore(start) && due.isBefore(end);
  }

  static bool isOverdue(DateTime? due, DateTime now) {
    if (due == null) return false;
    return due.isBefore(startOfDay(now));
  }

  static bool isUpcoming(DateTime? due, DateTime now) {
    if (due == null) return false;
    final tomorrow = startOfDay(now).add(const Duration(days: 1));
    return !due.isBefore(tomorrow);
  }

  static int compareForList(Task a, Task b) {
    if (a.isCompleted != b.isCompleted) {
      return a.isCompleted ? 1 : -1;
    }
    final aDue = a.dueAt;
    final bDue = b.dueAt;
    if (aDue == null && bDue == null) {
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    }
    if (aDue == null) return 1;
    if (bDue == null) return -1;
    final byDue = aDue.compareTo(bDue);
    if (byDue != 0) return byDue;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }

  /// Actual (ready) tasks first, then blocked children, parents before dependents.
  static List<Task> sortParentsFirst({
    required List<Task> tasks,
    required List<TaskDependency> dependencies,
    Set<String> blockedIds = const {},
  }) {
    if (tasks.length < 2) return List<Task>.from(tasks);

    final topo = _topoParentsFirst(
      tasks: tasks,
      dependencies: dependencies,
    );

    final actual = <Task>[];
    final blocked = <Task>[];
    final completed = <Task>[];
    for (final task in topo) {
      if (task.isCompleted) {
        completed.add(task);
      } else if (blockedIds.contains(task.id)) {
        blocked.add(task);
      } else {
        actual.add(task);
      }
    }
    return [...actual, ...blocked, ...completed];
  }

  static List<Task> _topoParentsFirst({
    required List<Task> tasks,
    required List<TaskDependency> dependencies,
  }) {
    final ids = {for (final task in tasks) task.id};
    final byId = {for (final task in tasks) task.id: task};
    final children = <String, List<String>>{
      for (final id in ids) id: <String>[],
    };
    final inDegree = <String, int>{for (final id in ids) id: 0};

    var hasEdge = false;
    for (final dep in dependencies) {
      if (!ids.contains(dep.fromTaskId) || !ids.contains(dep.toTaskId)) {
        continue;
      }
      if (dep.fromTaskId == dep.toTaskId) continue;
      children[dep.fromTaskId]!.add(dep.toTaskId);
      inDegree[dep.toTaskId] = inDegree[dep.toTaskId]! + 1;
      hasEdge = true;
    }

    if (!hasEdge) {
      return List<Task>.from(tasks)..sort(compareForList);
    }

    int compareIds(String a, String b) =>
        compareForList(byId[a]!, byId[b]!);

    final ready = [
      for (final entry in inDegree.entries)
        if (entry.value == 0) entry.key,
    ]..sort(compareIds);

    final ordered = <Task>[];
    final seen = <String>{};

    while (ready.isNotEmpty) {
      final id = ready.removeAt(0);
      if (!seen.add(id)) continue;
      ordered.add(byId[id]!);

      final unlocked = <String>[];
      for (final childId in children[id]!) {
        final next = inDegree[childId]! - 1;
        inDegree[childId] = next;
        if (next == 0) unlocked.add(childId);
      }
      unlocked.sort(compareIds);
      ready
        ..addAll(unlocked)
        ..sort(compareIds);
    }

    if (seen.length < tasks.length) {
      final leftover = [
        for (final task in tasks)
          if (!seen.contains(task.id)) task,
      ]..sort(compareForList);
      ordered.addAll(leftover);
    }

    return ordered;
  }

  /// Filters tasks for the selected sidebar nav id.
  static List<Task> forNav({
    required String navId,
    required List<Task> tasks,
    required Set<String> blockedIds,
    required Set<String> projectIds,
    required Set<String> tagIds,
    required bool showCompleted,
    Set<String> templateProjectIds = const {},
    List<TaskDependency> dependencies = const [],
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();

    Iterable<Task> filtered = tasks;

    switch (navId) {
      case 'actual':
        filtered = tasks.where(
          (t) =>
              !templateProjectIds.contains(t.projectId) &&
              !t.isCompleted &&
              !t.isDelegated &&
              !blockedIds.contains(t.id),
        );
      case 'today':
        filtered = tasks.where(
          (t) =>
              !templateProjectIds.contains(t.projectId) &&
              !t.isCompleted &&
              (isDueToday(t.dueAt, clock) || isOverdue(t.dueAt, clock)),
        );
      case 'upcoming':
        filtered = tasks.where(
          (t) =>
              !templateProjectIds.contains(t.projectId) &&
              !t.isCompleted &&
              isUpcoming(t.dueAt, clock),
        );
      case 'anytime':
        filtered = tasks.where(
          (t) =>
              !templateProjectIds.contains(t.projectId) &&
              !t.isCompleted &&
              t.dueAt == null,
        );
      case 'delegated':
        filtered = tasks.where(
          (t) =>
              !templateProjectIds.contains(t.projectId) &&
              !t.isCompleted &&
              t.isDelegated,
        );
      case 'completed':
        filtered = tasks.where(
          (t) =>
              !templateProjectIds.contains(t.projectId) && t.isCompleted,
        );
      default:
        if (projectIds.contains(navId)) {
          filtered = tasks.where((t) => t.projectId == navId);
        } else if (tagIds.contains(navId)) {
          filtered = tasks.where((t) => t.tagIds.contains(navId));
        }
    }

    if (navId != 'completed' && !showCompleted) {
      filtered = filtered.where((t) => !t.isCompleted);
    }

    return sortParentsFirst(
      tasks: filtered.toList(),
      dependencies: dependencies,
      blockedIds: blockedIds,
    );
  }

  /// Groups filtered tasks by project order.
  static List<TaskGroup> groupByProject({
    required List<Task> tasks,
    required List<Project> projects,
    List<TaskDependency> dependencies = const [],
    Set<String> blockedIds = const {},
  }) {
    final byId = {for (final p in projects) p.id: p};
    final buckets = <String, List<Task>>{};

    for (final task in tasks) {
      buckets.putIfAbsent(task.projectId, () => []).add(task);
    }

    final groups = <TaskGroup>[];
    for (final project in projects) {
      final items = buckets.remove(project.id);
      if (items == null || items.isEmpty) continue;
      groups.add(
        TaskGroup(
          project: project,
          tasks: sortParentsFirst(
            tasks: items,
            dependencies: dependencies,
            blockedIds: blockedIds,
          ),
        ),
      );
    }

    // Orphan projects (shouldn't happen with seeded data).
    for (final entry in buckets.entries) {
      if (entry.value.isEmpty) continue;
      groups.add(
        TaskGroup(
          project: byId[entry.key] ??
              Project(
                id: entry.key,
                name: entry.key,
                createdAt: DateTime.fromMillisecondsSinceEpoch(0),
              ),
          tasks: sortParentsFirst(
            tasks: entry.value,
            dependencies: dependencies,
            blockedIds: blockedIds,
          ),
        ),
      );
    }

    return groups;
  }
}

class TaskGroup {
  const TaskGroup({
    required this.project,
    required this.tasks,
  });

  final Project project;
  final List<Task> tasks;
}
