import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../mappers.dart';
import '../models/models.dart';
import '../sub_project_gates.dart';

enum SubProjectLinkResult {
  success,
  taskNotFound,
  projectNotFound,
  taskWrongProject,
  templateNotAllowed,
  cycleDetected,
  gateTaskAlreadyLinked,
  subProjectAlreadyLinked,
}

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
    final regular = existing.where((p) => !p.isTemplate);
    final maxOrder = regular.isEmpty
        ? -1
        : regular.map((p) => p.sortOrder).reduce((a, b) => a > b ? a : b);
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

  Future<Project> createTemplate({required String name}) async {
    final existing = await getAll();
    final templates = existing.where((p) => p.isTemplate);
    final maxOrder = templates.isEmpty
        ? -1
        : templates.map((p) => p.sortOrder).reduce((a, b) => a > b ? a : b);
    final trimmed = name.trim();
    final project = Project(
      id: 'project-${_uuid.v4()}',
      name: trimmed.isEmpty ? 'New Template' : trimmed,
      sortOrder: maxOrder + 1,
      createdAt: DateTime.now(),
      isTemplate: true,
    );
    await upsert(project);
    return project;
  }

  /// Deep-copies a project structure (tasks, tags, dependencies).
  /// All copied tasks are unchecked. Returns the new project and created rows.
  Future<({
    Project project,
    List<Task> tasks,
    List<TaskDependency> dependencies,
  })> duplicateProjectStructure({
    required String sourceProjectId,
    required bool asTemplate,
    String? name,
    required Future<List<Task>> Function(String projectId) loadTasks,
    required Future<List<TaskDependency>> Function() loadDependencies,
  }) async {
    final source = await getById(sourceProjectId);
    if (source == null) {
      throw StateError('Project not found: $sourceProjectId');
    }

    final allTasks = await loadTasks(sourceProjectId);
    final sourceTaskIds = {for (final t in allTasks) t.id};
    final allDeps = await loadDependencies();
    final sourceDeps = allDeps
        .where(
          (d) =>
              sourceTaskIds.contains(d.fromTaskId) &&
              sourceTaskIds.contains(d.toTaskId),
        )
        .toList();

    final existing = await getAll();
    final section = existing.where((p) => p.isTemplate == asTemplate);
    final maxOrder = section.isEmpty
        ? -1
        : section.map((p) => p.sortOrder).reduce((a, b) => a > b ? a : b);

    final trimmedName = (name ?? source.name).trim();
    final newProject = Project(
      id: 'project-${_uuid.v4()}',
      name: trimmedName.isEmpty
          ? (asTemplate ? 'New Template' : 'New Project')
          : trimmedName,
      sortOrder: maxOrder + 1,
      createdAt: DateTime.now(),
      isTemplate: asTemplate,
    );

    final idMap = <String, String>{};
    for (final task in allTasks) {
      idMap[task.id] = 'task-${_uuid.v4()}';
    }

    final now = DateTime.now();
    final newTasks = <Task>[];
    for (final task in allTasks) {
      newTasks.add(
        Task(
          id: idMap[task.id]!,
          projectId: newProject.id,
          title: task.title,
          notes: task.notes,
          isCompleted: false,
          dueAt: task.dueAt,
          delegate: task.delegate,
          location: task.location,
          latitude: task.latitude,
          longitude: task.longitude,
          locationNotified: false,
          colorValue: task.colorValue,
          positionX: task.positionX,
          positionY: task.positionY,
          createdAt: now,
          updatedAt: now,
          tagIds: task.tagIds,
        ),
      );
    }

    final newDeps = <TaskDependency>[];
    for (final dep in sourceDeps) {
      newDeps.add(
        TaskDependency(
          id: 'dep-${_uuid.v4()}',
          fromTaskId: idMap[dep.fromTaskId]!,
          toTaskId: idMap[dep.toTaskId]!,
        ),
      );
    }

    await _db.transaction(() async {
      await _db.into(_db.projects).insertOnConflictUpdate(
            ProjectsCompanion.insert(
              id: newProject.id,
              name: newProject.name,
              sortOrder: Value(newProject.sortOrder),
              createdAt: Value(newProject.createdAt),
              isHidden: Value(newProject.isHidden),
              vaultCiphertext: Value(newProject.vaultCiphertext),
              isTemplate: Value(newProject.isTemplate),
              collaborationMode:
                  Value(newProject.collaborationMode.wireValue),
              ownerUserId: Value(newProject.ownerUserId),
            ),
          );

      for (final task in newTasks) {
        await _db.into(_db.tasks).insertOnConflictUpdate(
              TasksCompanion.insert(
                id: task.id,
                projectId: task.projectId,
                title: task.title,
                notes: Value(task.notes),
                isHidden: Value(task.isHidden),
                vaultCiphertext: Value(task.vaultCiphertext),
                isCompleted: const Value(false),
                dueAt: Value(task.dueAt),
                delegate: Value(task.delegate),
                assigneeUserId: Value(task.assigneeUserId),
                location: Value(task.location),
                latitude: Value(task.latitude),
                longitude: Value(task.longitude),
                locationNotified: const Value(false),
                colorValue: Value(task.colorValue),
                positionX: Value(task.positionX),
                positionY: Value(task.positionY),
                createdAt: Value(task.createdAt),
                updatedAt: Value(task.updatedAt),
              ),
            );
        for (final tagId in task.tagIds) {
          await _db.into(_db.taskTags).insert(
                TaskTagsCompanion.insert(taskId: task.id, tagId: tagId),
              );
        }
      }

      for (final dep in newDeps) {
        await _db.into(_db.taskDependencies).insertOnConflictUpdate(
              TaskDependenciesCompanion.insert(
                id: dep.id,
                fromTaskId: dep.fromTaskId,
                toTaskId: dep.toTaskId,
              ),
            );
      }
    });

    return (project: newProject, tasks: newTasks, dependencies: newDeps);
  }

  Future<Project?> subProjectForGateTask(String taskId) async {
    final row = await (_db.select(_db.projects)
          ..where((p) => p.linkedTaskId.equals(taskId)))
        .getSingleOrNull();
    return row == null ? null : projectFromRow(row);
  }

  Future<List<Project>> subProjectsOf(String parentProjectId) async {
    final rows = await (_db.select(_db.projects)
          ..where((p) => p.parentProjectId.equals(parentProjectId)))
        .get();
    return rows.map(projectFromRow).toList();
  }

  Future<SubProjectLinkResult> _validateSubProjectLink({
    required String parentProjectId,
    required String linkedTaskId,
    required SubProjectLinkRole role,
    String? subProjectId,
    bool creating = false,
  }) async {
    final parent = await getById(parentProjectId);
    if (parent == null) return SubProjectLinkResult.projectNotFound;
    if (parent.isTemplate) return SubProjectLinkResult.templateNotAllowed;

    if (!creating && subProjectId != null) {
      final sub = await getById(subProjectId);
      if (sub == null) return SubProjectLinkResult.projectNotFound;
      if (sub.isTemplate) return SubProjectLinkResult.templateNotAllowed;
      if (subProjectId == parentProjectId) {
        return SubProjectLinkResult.cycleDetected;
      }
      if (sub.isGateLinked && sub.linkedTaskId != linkedTaskId) {
        return SubProjectLinkResult.subProjectAlreadyLinked;
      }
    }

    if (creating && subProjectId == parentProjectId) {
      return SubProjectLinkResult.cycleDetected;
    }

    final all = await getAll();
    if (!creating &&
        subProjectId != null &&
        SubProjectGates.wouldCreateProjectCycle(
          parentId: parentProjectId,
          childId: subProjectId,
          projects: all,
        )) {
      return SubProjectLinkResult.cycleDetected;
    }

    final taskRow = await (_db.select(_db.tasks)
          ..where((t) => t.id.equals(linkedTaskId)))
        .getSingleOrNull();
    if (taskRow == null) return SubProjectLinkResult.taskNotFound;
    if (taskRow.projectId != parentProjectId) {
      return SubProjectLinkResult.taskWrongProject;
    }

    for (final project in all) {
      if (project.id == subProjectId) continue;
      if (project.linkedTaskId == linkedTaskId) {
        return SubProjectLinkResult.gateTaskAlreadyLinked;
      }
    }

    return SubProjectLinkResult.success;
  }

  int _nextSiblingSortOrder(List<Project> all, String parentProjectId) {
    final siblings =
        all.where((p) => p.parentProjectId == parentProjectId).toList();
    if (siblings.isEmpty) return 0;
    return siblings.map((p) => p.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
  }

  Future<({Project? project, SubProjectLinkResult result})> createSubProject({
    required String parentProjectId,
    required String linkedTaskId,
    required SubProjectLinkRole role,
    required String name,
  }) async {
    final subProjectId = 'project-${_uuid.v4()}';
    final validation = await _validateSubProjectLink(
      parentProjectId: parentProjectId,
      linkedTaskId: linkedTaskId,
      role: role,
      subProjectId: subProjectId,
      creating: true,
    );
    if (validation != SubProjectLinkResult.success) {
      return (project: null, result: validation);
    }

    final all = await getAll();
    final trimmed = name.trim();
    final project = Project(
      id: subProjectId,
      name: trimmed.isEmpty ? 'Sub-project' : trimmed,
      sortOrder: _nextSiblingSortOrder(all, parentProjectId),
      createdAt: DateTime.now(),
      parentProjectId: parentProjectId,
      linkedTaskId: linkedTaskId,
      linkRole: role,
    );
    await upsert(project);
    return (project: project, result: SubProjectLinkResult.success);
  }

  Future<SubProjectLinkResult> linkSubProject({
    required String subProjectId,
    required String parentProjectId,
    required String linkedTaskId,
    required SubProjectLinkRole role,
  }) async {
    final sub = await getById(subProjectId);
    if (sub == null) return SubProjectLinkResult.projectNotFound;

    final validation = await _validateSubProjectLink(
      parentProjectId: parentProjectId,
      linkedTaskId: linkedTaskId,
      role: role,
      subProjectId: subProjectId,
    );
    if (validation != SubProjectLinkResult.success) return validation;

    final all = await getAll();
    final updated = sub.copyWith(
      parentProjectId: parentProjectId,
      linkedTaskId: linkedTaskId,
      linkRole: role,
      sortOrder: sub.parentProjectId == parentProjectId
          ? sub.sortOrder
          : _nextSiblingSortOrder(all, parentProjectId),
    );
    await upsert(updated);
    return SubProjectLinkResult.success;
  }

  Future<void> unlinkSubProject(String subProjectId) async {
    final sub = await getById(subProjectId);
    if (sub == null) return;
    await upsert(sub.copyWith(clearSubProjectLink: true));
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
            isHidden: Value(project.isHidden),
            vaultCiphertext: Value(project.vaultCiphertext),
            isTemplate: Value(project.isTemplate),
            parentProjectId: Value(project.parentProjectId),
            linkedTaskId: Value(project.linkedTaskId),
            linkRole: Value(project.linkRole?.value),
            collaborationMode: Value(project.collaborationMode.wireValue),
            ownerUserId: Value(project.ownerUserId),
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
