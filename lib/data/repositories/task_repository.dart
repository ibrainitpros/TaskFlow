import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/magic/magic_todo_service.dart';
import '../database/app_database.dart';
import '../dependency_graph.dart';
import '../due_date_constraints.dart';
import '../mappers.dart';
import '../models/models.dart';
import '../sub_project_gates.dart';

class TaskRepository {
  TaskRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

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

  /// Re-maps tasks whenever the task list or tag links change.
  Stream<List<Task>> _watchMappedTasks(Stream<List<TaskRow>> taskRows) {
    return Stream<List<TaskRow>>.multi((multi) {
      List<TaskRow>? latestRows;

      void emitIfReady() {
        final rows = latestRows;
        if (rows != null) multi.add(rows);
      }

      final tasksSub = taskRows.listen((rows) {
        latestRows = rows;
        emitIfReady();
      });
      final tagLinksSub = _db.select(_db.taskTags).watch().listen((_) {
        emitIfReady();
      });

      multi.onCancel = () async {
        await tasksSub.cancel();
        await tagLinksSub.cancel();
      };
    }).asyncMap(_mapTasks);
  }

  Stream<List<Task>> watchAll() {
    return _watchMappedTasks(_db.select(_db.tasks).watch());
  }

  Stream<List<Task>> watchByProject(String projectId) {
    final query = _db.select(_db.tasks)
      ..where((t) => t.projectId.equals(projectId));
    return _watchMappedTasks(query.watch());
  }

  Future<List<Task>> getAll() async {
    final rows = await _db.select(_db.tasks).get();
    return _mapTasks(rows);
  }

  Future<List<Task>> getByProject(String projectId) async {
    final rows = await (_db.select(_db.tasks)
          ..where((t) => t.projectId.equals(projectId)))
        .get();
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

  Future<List<Project>> _getAllProjects() async {
    final rows = await _db.select(_db.projects).get();
    return rows.map(projectFromRow).toList();
  }

  /// A task is blocked if any unfinished ancestor exists in its dependency line
  /// or if a parent-gate sub-project has not yet been unlocked.
  Future<Set<String>> blockedTaskIds({
    List<Task>? tasks,
    List<TaskDependency>? dependencies,
    List<Project>? projects,
  }) async {
    final allTasks = tasks ?? await getAll();
    final deps = dependencies ?? await getDependencies();
    final allProjects = projects ?? await _getAllProjects();
    return SubProjectGates.combinedBlockedTaskIds(
      tasks: allTasks,
      dependencies: deps,
      projects: allProjects,
    );
  }

  Future<NavCounts> computeNavCounts({
    List<Task>? tasks,
    List<TaskDependency>? dependencies,
    Set<String> excludeProjectIds = const {},
  }) async {
    final allTasks = tasks ?? await getAll();
    final deps = dependencies ?? await getDependencies();
    final blocked = await blockedTaskIds(tasks: allTasks, dependencies: deps);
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

    for (final task in allTasks) {
      byProject[task.projectId] = (byProject[task.projectId] ?? 0) + 1;

      for (final tagId in task.tagIds) {
        byTag[tagId] = (byTag[tagId] ?? 0) + 1;
      }

      if (excludeProjectIds.contains(task.projectId)) {
        continue;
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

  Future<void> updatePosition(
    String taskId, {
    required double positionX,
    required double positionY,
  }) async {
    final existing = await getById(taskId);
    if (existing == null) return;
    await upsert(
      existing.copyWith(
        positionX: positionX,
        positionY: positionY,
        updatedAt: DateTime.now(),
      ),
    );
  }

  /// Batch-update stored flowchart coordinates.
  Future<void> updatePositions(
    Map<String, ({double positionX, double positionY})> positions,
  ) async {
    if (positions.isEmpty) return;
    final now = DateTime.now();
    for (final entry in positions.entries) {
      final existing = await getById(entry.key);
      if (existing == null) continue;
      await upsert(
        existing.copyWith(
          positionX: entry.value.positionX,
          positionY: entry.value.positionY,
          updatedAt: now,
        ),
      );
    }
  }

  Future<bool> _isTemplateProject(String projectId) async {
    final row = await (_db.select(_db.projects)
          ..where((p) => p.id.equals(projectId)))
        .getSingleOrNull();
    return row?.isTemplate ?? false;
  }

  /// Returns false when marking complete while unfinished prerequisites exist,
  /// when the task is a sub-project gate (manual complete), or when the task
  /// belongs to a template project.
  Future<bool> setCompleted(
    String taskId,
    bool isCompleted, {
    bool bypassGateCheck = false,
    bool bypassAssigneeCheck = false,
    String? currentUserId,
  }) async {
    final existing = await getById(taskId);
    if (existing == null) return false;

    if (await _isTemplateProject(existing.projectId)) {
      return false;
    }

    if (!bypassAssigneeCheck &&
        isCompleted != existing.isCompleted &&
        !existing.canCompleteBy(currentUserId)) {
      return false;
    }

    if (isCompleted && !existing.isCompleted) {
      if (!bypassGateCheck) {
        final projects = await _getAllProjects();
        if (SubProjectGates.gateTaskIds(projects).contains(taskId)) {
          return false;
        }
      }
      final blocked = await blockedTaskIds();
      if (blocked.contains(taskId)) return false;
    }

    await upsert(
      existing.copyWith(
        isCompleted: isCompleted,
        updatedAt: DateTime.now(),
      ),
    );
    return true;
  }

  /// Auto-completes gate tasks whose sub-projects are fully done.
  /// Returns gate task ids that were completed.
  Future<List<String>> syncSubProjectGateCompletion() async {
    final completed = <String>[];
    while (true) {
      final projects = await _getAllProjects();
      final tasks = await getAll();
      final ready = SubProjectGates.subProjectsReadyToCompleteGate(
        projects: projects,
        tasks: tasks,
      );
      if (ready.isEmpty) break;

      var progressed = false;
      for (final subProject in ready) {
        final gateTaskId = subProject.linkedTaskId!;
        final ok = await setCompleted(
          gateTaskId,
          true,
          bypassGateCheck: true,
          bypassAssigneeCheck: true,
        );
        if (ok) {
          completed.add(gateTaskId);
          progressed = true;
        }
      }
      if (!progressed) break;
    }
    return completed;
  }

  Future<Task> createTask({
    required String projectId,
    required String title,
    String? notes,
    DateTime? dueAt,
    String? delegate,
    String? assigneeUserId,
    String? location,
    double? latitude,
    double? longitude,
    int? colorValue,
    double positionX = 80,
    double positionY = 80,
    List<String> tagIds = const [],
    String? id,
  }) async {
    final now = DateTime.now();
    final task = Task(
      id: id ?? _newId(),
      projectId: projectId,
      title: title.trim().isEmpty ? 'New task' : title.trim(),
      notes: notes,
      dueAt: dueAt,
      delegate: delegate,
      assigneeUserId: assigneeUserId,
      location: location,
      latitude: latitude,
      longitude: longitude,
      colorValue: colorValue,
      positionX: positionX,
      positionY: positionY,
      createdAt: now,
      updatedAt: now,
      tagIds: tagIds,
    );
    await upsert(task);
    return task;
  }

  /// Creates a child task and a dependency [parent] → [child].
  Future<Task> createDependentTask({
    required Task parent,
    String title = 'New task',
  }) async {
    final child = await createTask(
      projectId: parent.projectId,
      title: title,
      positionX: parent.positionX,
      positionY: parent.positionY + 130,
      tagIds: parent.tagIds,
      colorValue: parent.colorValue,
    );
    await upsertDependency(
      TaskDependency(
        id: _newId('dep'),
        fromTaskId: parent.id,
        toTaskId: child.id,
      ),
    );
    return child;
  }

  /// Creates a prerequisite (father) task and links [father] → [child].
  Future<Task> createPrerequisiteTask({
    required Task child,
    String title = 'New task',
  }) async {
    final father = await createTask(
      projectId: child.projectId,
      title: title,
      positionX: child.positionX,
      positionY: (child.positionY - 130).clamp(0.0, 5000.0),
      tagIds: child.tagIds,
      colorValue: child.colorValue,
    );
    await upsertDependency(
      TaskDependency(
        id: _newId('dep'),
        fromTaskId: father.id,
        toTaskId: child.id,
      ),
    );
    return father;
  }

  /// Creates Magic ToDo steps as a DAG ending at [goal].
  ///
  /// Uses each step's [MagicTodoStep.after] indices for edges. Steps with no
  /// outgoing edge to another step are linked to [goal] (supports parallel
  /// fan-in). Layout stacks by depth and spreads siblings horizontally.
  Future<List<Task>> createMagicPrerequisites({
    required Task goal,
    required List<MagicTodoStep> steps,
  }) async {
    final cleaned = <MagicTodoStep>[];
    for (final s in steps) {
      final title = s.title.trim();
      if (title.isEmpty) continue;
      cleaned.add(
        MagicTodoStep(
          title: title,
          notes: s.notes.trim(),
          after: s.after,
        ),
      );
    }
    if (cleaned.isEmpty) return const [];

    final n = cleaned.length;
    final after = List<List<int>>.generate(n, (_) => <int>[]);
    for (var i = 0; i < n; i++) {
      final seen = <int>{};
      for (final j in cleaned[i].after) {
        if (j < 0 || j >= n || j == i || !seen.add(j)) continue;
        after[i].add(j);
      }
    }

    // Depth = longest path from roots (for layout).
    final depth = List<int>.filled(n, 0);
    var changed = true;
    var guard = 0;
    while (changed && guard < n + 2) {
      changed = false;
      guard++;
      for (var i = 0; i < n; i++) {
        var d = 0;
        for (final j in after[i]) {
          final cand = depth[j] + 1;
          if (cand > d) d = cand;
        }
        if (d != depth[i]) {
          depth[i] = d;
          changed = true;
        }
      }
    }

    final maxDepth = depth.fold<int>(0, (a, b) => a > b ? a : b);
    final byDepth = <int, List<int>>{};
    for (var i = 0; i < n; i++) {
      byDepth.putIfAbsent(depth[i], () => []).add(i);
    }

    const rowGap = 130.0;
    const colGap = 220.0;
    final created = <Task>[];
    final positions = List<(double, double)>.filled(n, (0, 0));

    for (final entry in byDepth.entries) {
      final level = entry.key;
      final indices = entry.value;
      final y = (goal.positionY - (maxDepth - level + 1) * rowGap)
          .clamp(0.0, 5000.0);
      final startX =
          goal.positionX - ((indices.length - 1) * colGap) / 2;
      for (var k = 0; k < indices.length; k++) {
        final i = indices[k];
        positions[i] = (
          (startX + k * colGap).clamp(0.0, 5000.0),
          y,
        );
      }
    }

    for (var i = 0; i < n; i++) {
      final pos = positions[i];
      final step = await createTask(
        projectId: goal.projectId,
        title: cleaned[i].title,
        notes: cleaned[i].notes.isEmpty ? null : cleaned[i].notes,
        positionX: pos.$1,
        positionY: pos.$2,
        tagIds: goal.tagIds,
        colorValue: goal.colorValue,
      );
      created.add(step);
    }

    final hasOutgoing = List<bool>.filled(n, false);
    for (var i = 0; i < n; i++) {
      for (final j in after[i]) {
        // j → i (j is prerequisite of i)
        await upsertDependency(
          TaskDependency(
            id: _newId('dep'),
            fromTaskId: created[j].id,
            toTaskId: created[i].id,
          ),
        );
        hasOutgoing[j] = true;
      }
    }
    for (var i = 0; i < n; i++) {
      if (!hasOutgoing[i]) {
        await upsertDependency(
          TaskDependency(
            id: _newId('dep'),
            fromTaskId: created[i].id,
            toTaskId: goal.id,
          ),
        );
      }
    }
    return created;
  }

  /// Inserts a new task on the edge [fromTaskId] → [toTaskId].
  ///
  /// Resulting chain: parent → mid → child. Returns null if the edge or
  /// endpoints are missing.
  Future<Task?> insertTaskBetween({
    required String fromTaskId,
    required String toTaskId,
    String title = 'New task',
  }) async {
    final parent = await getById(fromTaskId);
    final child = await getById(toTaskId);
    if (parent == null || child == null) return null;

    final deps = await getDependencies();
    final hasEdge = deps.any(
      (d) => d.fromTaskId == fromTaskId && d.toTaskId == toTaskId,
    );
    if (!hasEdge) return null;

    final midX = ((parent.positionX + child.positionX) / 2).clamp(0.0, 5000.0);
    final midY = ((parent.positionY + child.positionY) / 2).clamp(0.0, 5000.0);

    final mid = await createTask(
      projectId: parent.projectId,
      title: title,
      positionX: midX,
      positionY: midY,
      tagIds: parent.tagIds,
      colorValue: parent.colorValue,
    );

    await unlinkDependency(fromTaskId: fromTaskId, toTaskId: toTaskId);
    await upsertDependency(
      TaskDependency(
        id: _newId('dep'),
        fromTaskId: fromTaskId,
        toTaskId: mid.id,
      ),
    );
    await upsertDependency(
      TaskDependency(
        id: _newId('dep'),
        fromTaskId: mid.id,
        toTaskId: toTaskId,
      ),
    );
    return mid;
  }

  Future<void> deleteTask(String taskId) async {
    await (_db.delete(_db.taskTags)..where((t) => t.taskId.equals(taskId))).go();
    await (_db.delete(_db.taskDependencies)
          ..where(
            (t) => t.fromTaskId.equals(taskId) | t.toTaskId.equals(taskId),
          ))
        .go();
    await (_db.delete(_db.tasks)..where((t) => t.id.equals(taskId))).go();
  }

  static String _newId([String prefix = 'task']) => '$prefix-${_uuid.v4()}';

  Future<void> upsert(Task task) async {
    var resolved = task;
    if (await _isTemplateProject(task.projectId)) {
      resolved = task.copyWith(isCompleted: false);
    }

    // Write task row + tag links in one transaction so watchers never see a
    // task update before its tags are committed (which looked like delayed
    // tag application).
    await _db.transaction(() async {
      await _db.into(_db.tasks).insertOnConflictUpdate(
            TasksCompanion.insert(
              id: resolved.id,
              projectId: resolved.projectId,
              title: resolved.title,
              notes: Value(resolved.notes),
              isHidden: Value(resolved.isHidden),
              vaultCiphertext: Value(resolved.vaultCiphertext),
              isCompleted: Value(resolved.isCompleted),
              dueAt: Value(resolved.dueAt),
              delegate: Value(resolved.delegate),
              assigneeUserId: Value(resolved.assigneeUserId),
              location: Value(resolved.location),
              latitude: Value(resolved.latitude),
              longitude: Value(resolved.longitude),
              locationNotified: Value(resolved.locationNotified),
              colorValue: Value(resolved.colorValue),
              positionX: Value(resolved.positionX),
              positionY: Value(resolved.positionY),
              createdAt: Value(resolved.createdAt),
              updatedAt: Value(resolved.updatedAt),
            ),
          );

      await (_db.delete(_db.taskTags)
            ..where((t) => t.taskId.equals(resolved.id)))
          .go();
      for (final tagId in resolved.tagIds) {
        await _db.into(_db.taskTags).insert(
              TaskTagsCompanion.insert(taskId: resolved.id, tagId: tagId),
            );
      }
    });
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

  /// Links [fromTaskId] (father) → [toTaskId] (child). Child waits on father.
  Future<LinkResult> linkDependency({
    required String fromTaskId,
    required String toTaskId,
  }) async {
    final deps = await getDependencies();
    if (DependencyGraph.alreadyLinked(
          fromId: fromTaskId,
          toId: toTaskId,
          dependencies: deps,
        ) ||
        DependencyGraph.wouldCreateCycle(
          fromId: fromTaskId,
          toId: toTaskId,
          dependencies: deps,
        )) {
      return LinkResult.duplicateOrCycle;
    }

    final tasks = await getAll();
    if (DueDateConstraints.dueDatesConflictForLink(
      fromId: fromTaskId,
      toId: toTaskId,
      tasks: tasks,
      dependencies: deps,
    )) {
      return LinkResult.dueDateConflict;
    }

    await upsertDependency(
      TaskDependency(
        id: _newId('dep'),
        fromTaskId: fromTaskId,
        toTaskId: toTaskId,
      ),
    );
    return LinkResult.ok;
  }

  Future<void> unlinkDependency({
    required String fromTaskId,
    required String toTaskId,
  }) async {
    await (_db.delete(_db.taskDependencies)
          ..where(
            (t) =>
                t.fromTaskId.equals(fromTaskId) & t.toTaskId.equals(toTaskId),
          ))
        .go();
  }

  /// Reverses father→child to child→father and swaps their stored positions.
  Future<LinkResult> reverseDependency({
    required String fromTaskId,
    required String toTaskId,
  }) async {
    final deps = await getDependencies();
    final matched = deps.where(
      (d) => d.fromTaskId == fromTaskId && d.toTaskId == toTaskId,
    );
    if (matched.isEmpty) return LinkResult.duplicateOrCycle;

    final without = [
      for (final dep in deps)
        if (!(dep.fromTaskId == fromTaskId && dep.toTaskId == toTaskId)) dep,
    ];
    if (DependencyGraph.alreadyLinked(
          fromId: toTaskId,
          toId: fromTaskId,
          dependencies: without,
        ) ||
        DependencyGraph.wouldCreateCycle(
          fromId: toTaskId,
          toId: fromTaskId,
          dependencies: without,
        )) {
      return LinkResult.duplicateOrCycle;
    }

    final tasks = await getAll();
    if (DueDateConstraints.dueDatesConflictForLink(
      fromId: toTaskId,
      toId: fromTaskId,
      tasks: tasks,
      dependencies: without,
    )) {
      return LinkResult.dueDateConflict;
    }

    await unlinkDependency(fromTaskId: fromTaskId, toTaskId: toTaskId);
    await upsertDependency(
      TaskDependency(
        id: _newId('dep'),
        fromTaskId: toTaskId,
        toTaskId: fromTaskId,
      ),
    );

    final father = await getById(fromTaskId);
    final child = await getById(toTaskId);
    if (father != null && child != null) {
      await updatePositions({
        fromTaskId: (
          positionX: child.positionX,
          positionY: child.positionY,
        ),
        toTaskId: (
          positionX: father.positionX,
          positionY: father.positionY,
        ),
      });
    }
    return LinkResult.ok;
  }
}
