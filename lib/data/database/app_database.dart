import 'package:drift/drift.dart';

import 'connection.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Projects,
    Tasks,
    Tags,
    TaskTags,
    TaskDependencies,
    ProjectMembers,
    ProjectInvites,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          // Column adds must be idempotent: web IndexedDB can retain columns
          // after a failed/partial upgrade while schema_version stays low.
          if (from < 2) {
            await _addColumnIfMissing(m, tasks, tasks.latitude);
            await _addColumnIfMissing(m, tasks, tasks.longitude);
            await _addColumnIfMissing(m, tasks, tasks.locationNotified);
          }
          if (from < 3) {
            await _addColumnIfMissing(m, projects, projects.isHidden);
            await _addColumnIfMissing(m, projects, projects.vaultCiphertext);
            await _addColumnIfMissing(m, tasks, tasks.isHidden);
            await _addColumnIfMissing(m, tasks, tasks.vaultCiphertext);
          }
          if (from < 4) {
            await _addColumnIfMissing(m, projects, projects.isTemplate);
          }
          if (from < 5) {
            await _addColumnIfMissing(m, projects, projects.parentProjectId);
            await _addColumnIfMissing(m, projects, projects.linkedTaskId);
            await _addColumnIfMissing(m, projects, projects.linkRole);
          }
          if (from < 6) {
            await _addColumnIfMissing(
              m,
              projects,
              projects.collaborationMode,
            );
            await _addColumnIfMissing(m, projects, projects.ownerUserId);
            await _addColumnIfMissing(m, tasks, tasks.assigneeUserId);
            await _createTableIfMissing(m, projectMembers);
            await _createTableIfMissing(m, projectInvites);
          }
        },
      );

  Future<bool> _tableHasColumn(String tableName, String columnName) async {
    final rows = await customSelect('PRAGMA table_info("$tableName")').get();
    return rows.any((row) => row.read<String>('name') == columnName);
  }

  Future<bool> _tableExists(String tableName) async {
    final row = await customSelect(
      "SELECT 1 AS ok FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [Variable.withString(tableName)],
      readsFrom: {},
    ).getSingleOrNull();
    return row != null;
  }

  Future<void> _addColumnIfMissing(
    Migrator m,
    TableInfo table,
    GeneratedColumn column,
  ) async {
    if (await _tableHasColumn(table.actualTableName, column.name)) return;
    await m.addColumn(table, column);
  }

  Future<void> _createTableIfMissing(Migrator m, TableInfo table) async {
    if (await _tableExists(table.actualTableName)) return;
    await m.createTable(table);
  }

  /// Wipes all local rows (used when cloud data replaces the cache).
  Future<void> clearAllData() async {
    await transaction(() async {
      await delete(projectInvites).go();
      await delete(projectMembers).go();
      await delete(taskTags).go();
      await delete(taskDependencies).go();
      await delete(tasks).go();
      await delete(tags).go();
      await delete(projects).go();
    });
  }
}
