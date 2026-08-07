import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../mappers.dart';
import '../models/models.dart';

class ProjectRepository {
  ProjectRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  Stream<List<Project>> watchAll() {
    final query = _db.select(_db.projects)
      ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]);
    return query.watch().map((rows) => rows.map(projectFromRow).toList());
  }

  Future<List<Project>> getAll() async {
    final rows = await (_db.select(_db.projects)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    return rows.map(projectFromRow).toList();
  }

  Future<Project?> getById(String id) async {
    final row = await (_db.select(_db.projects)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : projectFromRow(row);
  }

  Future<Project> createProject({required String name}) async {
    final existing = await getAll();
    final maxOrder = existing.isEmpty
        ? -1
        : existing.map((p) => p.sortOrder).reduce((a, b) => a > b ? a : b);
    final trimmed = name.trim();
    final project = Project(
      id: 'project-${_uuid.v4()}',
      name: trimmed.isEmpty ? 'New Project' : trimmed,
      sortOrder: maxOrder + 1,
      createdAt: DateTime.now(),
    );
    await upsert(project);
    return project;
  }

  Future<void> upsert(Project project) async {
    await _db
        .into(_db.projects)
        .insertOnConflictUpdate(
          ProjectsCompanion.insert(
            id: project.id,
            name: project.name,
            sortOrder: Value(project.sortOrder),
            createdAt: Value(project.createdAt),
          ),
        );
  }

  /// Deletes the project and all of its tasks (tags + dependencies).
  /// Returns the deleted task ids so callers can cancel reminders.
  Future<List<String>> deleteProject(String projectId) {
    return _db.transaction(() async {
      final taskRows = await (_db.select(_db.tasks)
            ..where((t) => t.projectId.equals(projectId)))
          .get();
      final taskIds = taskRows.map((row) => row.id).toList();

      if (taskIds.isNotEmpty) {
        await (_db.delete(_db.taskTags)
              ..where((t) => t.taskId.isIn(taskIds)))
            .go();
        await (_db.delete(_db.taskDependencies)
              ..where(
                (t) =>
                    t.fromTaskId.isIn(taskIds) | t.toTaskId.isIn(taskIds),
              ))
            .go();
        await (_db.delete(_db.tasks)
              ..where((t) => t.projectId.equals(projectId)))
            .go();
      }

      await (_db.delete(_db.projects)..where((t) => t.id.equals(projectId)))
          .go();
      return taskIds;
    });
  }
}
