import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../mappers.dart';
import '../models/models.dart';

class ProjectRepository {
  ProjectRepository(this._db);

  final AppDatabase _db;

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
}
