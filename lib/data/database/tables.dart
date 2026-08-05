import 'package:drift/drift.dart';

/// Projects contain a flowchart of related tasks.
@DataClassName('ProjectRow')
class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// Tasks are nodes in a project flowchart (or smart-list views).
@DataClassName('TaskRow')
class Tasks extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text().references(Projects, #id)();
  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get dueAt => dateTime().nullable()();
  TextColumn get delegate => text().nullable()();
  TextColumn get location => text().nullable()();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  /// Avoid repeating proximity alerts until location changes / task resets.
  BoolColumn get locationNotified =>
      boolean().withDefault(const Constant(false))();
  /// ARGB int for soft pastel highlight / card accent.
  IntColumn get colorValue => integer().nullable()();
  /// Flowchart canvas position.
  RealColumn get positionX => real().withDefault(const Constant(0))();
  RealColumn get positionY => real().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TagRow')
class Tags extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get colorValue => integer()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TaskTagRow')
class TaskTags extends Table {
  TextColumn get taskId => text().references(Tasks, #id)();
  TextColumn get tagId => text().references(Tags, #id)();

  @override
  Set<Column> get primaryKey => {taskId, tagId};
}

/// Directed dependency: [fromTaskId] must finish before [toTaskId] is unblocked.
@DataClassName('TaskDependencyRow')
class TaskDependencies extends Table {
  TextColumn get id => text()();
  @ReferenceName('outgoingDependencies')
  TextColumn get fromTaskId => text().references(Tasks, #id)();
  @ReferenceName('incomingDependencies')
  TextColumn get toTaskId => text().references(Tasks, #id)();

  @override
  Set<Column> get primaryKey => {id};
}
