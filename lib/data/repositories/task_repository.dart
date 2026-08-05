import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../mappers.dart';
import '../models/models.dart';

class TaskRepository {
  TaskRepository(this._db);

  final AppDatabase _db;

  Future<Map<String, List<String>>> _tagIdsByTask() async {
    final rows = await _db.select(_db.taskTags).get();
    final map = <String, List<String>>{};
    for (final row in rows) {
      map.putIfAbsent(row.taskId, () => []).add(row.tagId);
    }
    return map;
  }

  Future<List<Task>> _mapTasks(List<TaskRow> rows) async {
    final tags = await _tagIdsByTask();
    return rows
        .map((row) => taskFromRow(row, tagIds: tags[row.id] ?? const []))
        .toList();
  }

  Stream<List<Task>> watchAll() {
    return _db.select(_db.tasks).watch().asyncMap(_mapTasks);
  }

  Stream<List<Task>> watchByProject(String projectId) {
    final query = _db.select(_db.tasks)
      ..where((t) => t.projectId.equals(projectId));
    return query.watch().asyncMap(_mapTasks);
  }

  Future<List<Task>> getAll() async {
    final rows = await _db.select(_db.tasks).get();
    return _mapTasks(rows);
  }

  Future<Task?> getById(String id) async {
    final row = await (_db.select(_db.tasks)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return null;
    final mapped = await _mapTasks([row]);
    return mapped.first;
  }

  Stream<List<TaskDependency>> watchDependencies() {
    return _db
        .select(_db.taskDependencies)
        .watch()
        .map((rows) => rows.map(dependencyFromRow).toList());
  }

  Future<List<TaskDependency>> getDependencies() async {
    final rows = await _db.select(_db.taskDependencies).get();
    return rows.map(dependencyFromRow).toList();
  }

  /// A task is blocked if any unfinished predecessor points to it.
  Future<Set<String>> blockedTaskIds({
    List<Task>? tasks,
    List<TaskDependency>? dependencies,
  }) async {
    final allTasks = tasks ?? await getAll();
    final deps = dependencies ?? await getDependencies();
    final incomplete = {
      for (final t in allTasks)
        if (!t.isCompleted) t.id,
    };
    final blocked = <String>{};
    for (final dep in deps) {
      if (incomplete.contains(dep.fromTaskId)) {
        blocked.add(dep.toTaskId);
      }
    }
    return blocked;
  }

  Future<NavCounts> computeNavCounts() async {
    final tasks = await getAll();
    final deps = await getDependencies();
    final blocked = await blockedTaskIds(tasks: tasks, dependencies: deps);
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final endOfToday = startOfToday.add(const Duration(days: 1));

    var actual = 0;
    var today = 0;
    var upcoming = 0;
    var anytime = 0;
    var delegated = 0;
    var completed = 0;
    final byProject = <String, int>{};
    final byTag = <String, int>{};

    for (final task in tasks) {
      byProject[task.projectId] = (byProject[task.projectId] ?? 0) + 1;

      for (final tagId in task.tagIds) {
        byTag[tagId] = (byTag[tagId] ?? 0) + 1;
      }

      if (task.isCompleted) {
        completed++;
        continue;
      }

      if (task.isDelegated) {
        delegated++;
      }

      final due = task.dueAt;
      if (due == null) {
        anytime++;
      } else if (!due.isBefore(startOfToday) && due.isBefore(endOfToday)) {
        today++;
      } else if (due.isAfter(endOfToday) || due.isAtSameMomentAs(endOfToday)) {
        upcoming++;
      } else {
        // Overdue incomplete tasks still count toward "actual" focus.
        today++;
      }

      // "Actual" = incomplete, not delegated, not blocked by unfinished deps.
      if (!task.isDelegated && !blocked.contains(task.id)) {
        actual++;
      }
    }

    return NavCounts(
      actual: actual,
      today: today,
      upcoming: upcoming,
      anytime: anytime,
      delegated: delegated,
      completed: completed,
      byProject: byProject,
      byTag: byTag,
    );
  }

  Future<void> upsert(Task task) async {
    await _db.into(_db.tasks).insertOnConflictUpdate(
          TasksCompanion.insert(
            id: task.id,
            projectId: task.projectId,
            title: task.title,
            notes: Value(task.notes),
            isCompleted: Value(task.isCompleted),
            dueAt: Value(task.dueAt),
            delegate: Value(task.delegate),
            location: Value(task.location),
            colorValue: Value(task.colorValue),
            positionX: Value(task.positionX),
            positionY: Value(task.positionY),
            createdAt: Value(task.createdAt),
            updatedAt: Value(task.updatedAt),
          ),
        );

    await (_db.delete(_db.taskTags)
          ..where((t) => t.taskId.equals(task.id)))
        .go();
    for (final tagId in task.tagIds) {
      await _db.into(_db.taskTags).insert(
            TaskTagsCompanion.insert(taskId: task.id, tagId: tagId),
          );
    }
  }

  Future<void> upsertDependency(TaskDependency dependency) async {
    await _db.into(_db.taskDependencies).insertOnConflictUpdate(
          TaskDependenciesCompanion.insert(
            id: dependency.id,
            fromTaskId: dependency.fromTaskId,
            toTaskId: dependency.toTaskId,
          ),
        );
  }
}
