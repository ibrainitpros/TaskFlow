import 'package:drift/drift.dart';

/// Projects contain a flowchart of related tasks.
@DataClassName('ProjectRow')
class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get isHidden => boolean().withDefault(const Constant(false))();
  TextColumn get vaultCiphertext => text().nullable()();
  BoolColumn get isTemplate => boolean().withDefault(const Constant(false))();
  /// Parent project when this project is a sub-project (sidebar nesting).
  TextColumn get parentProjectId => text().nullable().references(Projects, #id)();
  /// Gate task in [parentProjectId] that controls / reflects sub-project progress.
  TextColumn get linkedTaskId => text().nullable()();
  /// 0 = parent gate, 1 = child gate. Set together with [linkedTaskId].
  IntColumn get linkRole => integer().nullable()();
  /// view_complete | assign_complete | full_edit
  TextColumn get collaborationMode =>
      text().withDefault(const Constant('view_complete'))();
  /// Cloud owner uuid. Null means current signed-in user owns this local row.
  TextColumn get ownerUserId => text().nullable()();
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
  BoolColumn get isHidden => boolean().withDefault(const Constant(false))();
  TextColumn get vaultCiphertext => text().nullable()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get dueAt => dateTime().nullable()();
  TextColumn get delegate => text().nullable()();
  /// Auth user id when assigned to a team member (shared projects).
  TextColumn get assigneeUserId => text().nullable()();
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

@DataClassName('ProjectMemberRow')
class ProjectMembers extends Table {
  TextColumn get ownerUserId => text()();
  TextColumn get projectId => text().references(Projects, #id)();
  TextColumn get memberUserId => text()();
  TextColumn get email => text().nullable()();
  TextColumn get displayName => text().nullable()();
  DateTimeColumn get joinedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {ownerUserId, projectId, memberUserId};
}

@DataClassName('ProjectInviteRow')
class ProjectInvites extends Table {
  TextColumn get id => text()();
  TextColumn get ownerUserId => text()();
  TextColumn get projectId => text().references(Projects, #id)();
  TextColumn get email => text()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
