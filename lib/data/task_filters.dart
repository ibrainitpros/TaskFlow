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

  /// Filters tasks for the selected sidebar nav id.
  static List<Task> forNav({
    required String navId,
    required List<Task> tasks,
    required Set<String> blockedIds,
    required Set<String> projectIds,
    required Set<String> tagIds,
    required bool showCompleted,
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();

    Iterable<Task> filtered = tasks;

    switch (navId) {
      case 'actual':
        filtered = tasks.where(
          (t) =>
              !t.isCompleted &&
              !t.isDelegated &&
              !blockedIds.contains(t.id),
        );
      case 'today':
        filtered = tasks.where(
          (t) =>
              !t.isCompleted &&
              (isDueToday(t.dueAt, clock) || isOverdue(t.dueAt, clock)),
        );
      case 'upcoming':
        filtered = tasks.where(
          (t) => !t.isCompleted && isUpcoming(t.dueAt, clock),
        );
      case 'anytime':
        filtered = tasks.where((t) => !t.isCompleted && t.dueAt == null);
      case 'delegated':
        filtered = tasks.where((t) => !t.isCompleted && t.isDelegated);
      case 'completed':
        filtered = tasks.where((t) => t.isCompleted);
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

    final list = filtered.toList()
      ..sort((a, b) {
        if (a.isCompleted != b.isCompleted) {
          return a.isCompleted ? 1 : -1;
        }
        final aDue = a.dueAt;
        final bDue = b.dueAt;
        if (aDue == null && bDue == null) {
          return a.title.compareTo(b.title);
        }
        if (aDue == null) return 1;
        if (bDue == null) return -1;
        final byDue = aDue.compareTo(bDue);
        if (byDue != 0) return byDue;
        return a.title.compareTo(b.title);
      });

    return list;
  }

  /// Groups filtered tasks by project order.
  static List<TaskGroup> groupByProject({
    required List<Task> tasks,
    required List<Project> projects,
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
      groups.add(TaskGroup(project: project, tasks: items));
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
          tasks: entry.value,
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
