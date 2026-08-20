import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/location/location_proximity_monitor.dart';
import '../core/location/location_resolver.dart';
import '../core/magic/magic_generating_provider.dart';
import '../core/magic/magic_todo_service.dart';
import '../core/magic/spiciness_provider.dart';
import '../core/notifications/task_reminder_service.dart';
import '../features/auth/auth_providers.dart';
import '../features/vault/vault_providers.dart';
import '../features/vault/vault_visibility.dart';
import '../features/shell/shell_state.dart';
import 'database/app_database.dart';
import 'due_date_constraints.dart';
import 'models/models.dart';
import 'repositories/project_repository.dart';
import 'repositories/tag_repository.dart';
import 'repositories/task_repository.dart';
import 'repositories/team_repository.dart';
import 'seed/seed_data.dart';
import 'sub_project_gates.dart';
import 'sync/cloud_sync_service.dart';
import 'sync/team_cloud_service.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final taskReminderProvider = Provider<TaskReminderService>((ref) {
  if (kIsWeb) return NoopTaskReminderService();
  return LocalTaskReminderService();
});

final locationResolverProvider = Provider<LocationResolver>((ref) {
  if (kIsWeb) return NoopLocationResolver();
  return AppLocationResolver();
});

final projectRepositoryProvider = Provider<ProjectRepository>((ref) {
  return ProjectRepository(ref.watch(appDatabaseProvider));
});

final tagRepositoryProvider = Provider<TagRepository>((ref) {
  return TagRepository(ref.watch(appDatabaseProvider));
});

final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  return TaskRepository(ref.watch(appDatabaseProvider));
});

final teamRepositoryProvider = Provider<TeamRepository>((ref) {
  return TeamRepository(ref.watch(appDatabaseProvider));
});

final cloudSyncServiceProvider = Provider<CloudSyncService>((ref) {
  return CloudSyncService(
    db: ref.watch(appDatabaseProvider),
    projects: ref.watch(projectRepositoryProvider),
    tags: ref.watch(tagRepositoryProvider),
    tasks: ref.watch(taskRepositoryProvider),
    team: ref.watch(teamRepositoryProvider),
  );
});

final teamCloudServiceProvider = Provider<TeamCloudService>((ref) {
  return TeamCloudService(
    projects: ref.watch(projectRepositoryProvider),
    team: ref.watch(teamRepositoryProvider),
  );
});

final cloudSyncProvider = Provider<CloudSync>((ref) {
  return ref.watch(cloudSyncServiceProvider);
});

final signOutProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    // Upload local-only rows (templates, etc.) while the session is still valid.
    final sync = ref.read(cloudSyncServiceProvider);
    try {
      await sync.pushAllLocal();
    } catch (e, st) {
      debugPrint('pushAllLocal before sign-out failed: $e\n$st');
    }
    ref.read(vaultRevealedProvider.notifier).conceal();
    sync.clearInitialSyncMarker();
    await ref.read(authServiceProvider).signOut();
  };
});

/// Soft refresh from cloud when the app returns to foreground.
final refreshFromCloudProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    final sync = ref.read(cloudSyncServiceProvider);
    if (!sync.hasCompletedInitialSync) return;
    try {
      await sync.pullAllRemote();
    } catch (e, st) {
      debugPrint('Refresh from cloud failed: $e\n$st');
    }
  };
});

/// Opens DB, seeds if empty (for first-login upload), then syncs with cloud.
final sessionReadyProvider = FutureProvider<void>((ref) async {
  final userId = ref.watch(authUserProvider)?.id;
  if (userId == null) return;

  final db = ref.watch(appDatabaseProvider);
  final sync = ref.watch(cloudSyncServiceProvider);

  final remoteEmpty = await sync.isRemoteEmpty();
  if (remoteEmpty) {
    // Upload local snapshot (demo seed if this device is empty).
    await SeedData(db).ensureSeeded();
  }
  await sync.syncOnSignIn();
});

/// Completes when the signed-in session has finished initial sync.
final databaseReadyProvider = FutureProvider<void>((ref) async {
  await ref.watch(sessionReadyProvider.future);
});

/// Initializes notifications and schedules reminders for existing tasks.
final remindersReadyProvider = FutureProvider<void>((ref) async {
  await ref.watch(databaseReadyProvider.future);
  final reminders = ref.watch(taskReminderProvider);
  await reminders.init();
  final tasks = await ref.read(taskRepositoryProvider).getAll();
  await reminders.syncAll(tasks);
});

/// Starts foreground proximity checks for location reminders.
final locationMonitorProvider = Provider<LocationProximityMonitor>((ref) {
  final monitor = LocationProximityMonitor(
    repository: ref.watch(taskRepositoryProvider),
    reminders: ref.watch(taskReminderProvider),
  );
  ref.onDispose(monitor.stop);
  return monitor;
});

final locationMonitorReadyProvider = FutureProvider<void>((ref) async {
  await ref.watch(databaseReadyProvider.future);
  await ref.watch(remindersReadyProvider.future);
  await ref.watch(locationMonitorProvider).start();
});

final projectsProvider = StreamProvider<List<Project>>((ref) {
  ref.watch(databaseReadyProvider);
  return ref.watch(projectRepositoryProvider).watchAll();
});

final projectMembersProvider =
    StreamProvider.family<List<ProjectMember>, String>((ref, projectId) {
  ref.watch(databaseReadyProvider);
  return ref.watch(teamRepositoryProvider).watchMembers(projectId);
});

final projectInvitesProvider =
    StreamProvider.family<List<ProjectInvite>, String>((ref, projectId) {
  ref.watch(databaseReadyProvider);
  return ref.watch(teamRepositoryProvider).watchInvites(projectId);
});

final sharedProjectIdsProvider = StreamProvider<Set<String>>((ref) {
  ref.watch(databaseReadyProvider);
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.projectMembers)).watch().map(
        (rows) => {for (final row in rows) row.projectId},
      );
});

/// Vault-aware project list for UI (all visible projects + templates).
final uiProjectsProvider = Provider<AsyncValue<List<Project>>>((ref) {
  return ref.watch(visibleProjectsProvider);
});

/// Regular (non-template) projects for the Projects sidebar section.
final uiRegularProjectsProvider = Provider<AsyncValue<List<Project>>>((ref) {
  return ref.watch(visibleProjectsProvider).whenData(
        (projects) => projects.where((p) => !p.isTemplate).toList(),
      );
});

/// Template projects for the Templates sidebar section.
final uiTemplatesProvider = Provider<AsyncValue<List<Project>>>((ref) {
  return ref.watch(visibleProjectsProvider).whenData(
        (projects) => projects.where((p) => p.isTemplate).toList(),
      );
});

/// Template project ids — excluded from smart-list counts and filters.
final templateProjectIdsProvider = Provider<Set<String>>((ref) {
  final projects = ref.watch(uiProjectsProvider).value ?? const [];
  return {for (final p in projects) if (p.isTemplate) p.id};
});

/// Currently selected nav item when it is a project or template.
final selectedProjectProvider = Provider<Project?>((ref) {
  final navId = ref.watch(shellProvider).selectedNavId;
  final projects = ref.watch(uiProjectsProvider).value ?? const [];
  return projects.where((p) => p.id == navId).firstOrNull;
});

/// True when viewing a template (completion toggles disabled).
final isTemplateContextProvider = Provider<bool>((ref) {
  return ref.watch(selectedProjectProvider)?.isTemplate ?? false;
});

final tagsProvider = StreamProvider<List<Tag>>((ref) {
  ref.watch(databaseReadyProvider);
  return ref.watch(tagRepositoryProvider).watchAll();
});

final tasksProvider = StreamProvider<List<Task>>((ref) {
  ref.watch(databaseReadyProvider);
  return ref.watch(taskRepositoryProvider).watchAll();
});

/// Vault-aware task list for UI.
final uiTasksProvider = Provider<AsyncValue<List<Task>>>((ref) {
  return ref.watch(visibleTasksProvider);
});

final dependenciesProvider = StreamProvider<List<TaskDependency>>((ref) {
  ref.watch(databaseReadyProvider);
  return ref.watch(taskRepositoryProvider).watchDependencies();
});

final navCountsProvider = FutureProvider<NavCounts>((ref) async {
  await ref.watch(databaseReadyProvider.future);
  final tasks = await ref.watch(visibleTasksProvider.future);
  final deps = ref.watch(dependenciesProvider).value ?? const [];
  final templateIds = ref.watch(templateProjectIdsProvider);
  return ref.read(taskRepositoryProvider).computeNavCounts(
        tasks: tasks,
        dependencies: deps,
        excludeProjectIds: templateIds,
      );
});

final blockedTaskIdsProvider = Provider<Set<String>>((ref) {
  final tasks = ref.watch(uiTasksProvider).value ?? const [];
  final deps = ref.watch(dependenciesProvider).value ?? const [];
  final projects = ref.watch(uiProjectsProvider).value ?? const [];
  return SubProjectGates.combinedBlockedTaskIds(
    tasks: tasks,
    dependencies: deps,
    projects: projects,
  );
});

final gateTaskIdsProvider = Provider<Set<String>>((ref) {
  final projects = ref.watch(uiProjectsProvider).value ?? const [];
  return SubProjectGates.gateTaskIds(projects);
});

final subProjectByGateTaskProvider = Provider<Map<String, Project>>((ref) {
  final projects = ref.watch(uiProjectsProvider).value ?? const [];
  return SubProjectGates.subProjectByLinkedTaskId(projects);
});

final projectActionsProvider = Provider<ProjectActions>((ref) {
  return ProjectActions(
    repository: ref.watch(projectRepositoryProvider),
    taskRepository: ref.watch(taskRepositoryProvider),
    reminders: ref.watch(taskReminderProvider),
    sync: ref.watch(cloudSyncProvider),
  );
});

class ProjectActions {
  ProjectActions({
    required this.repository,
    required this.taskRepository,
    required this.reminders,
    required this.sync,
  });

  final ProjectRepository repository;
  final TaskRepository taskRepository;
  final TaskReminderService reminders;
  final CloudSync sync;

  Future<void> _syncDuplicateResult(
    ({
      Project project,
      List<Task> tasks,
      List<TaskDependency> dependencies,
    }) result,
  ) async {
    await _syncProject(result.project);
    for (final task in result.tasks) {
      try {
        await sync.upsertTask(task);
      } catch (e, st) {
        debugPrint('Failed to sync task ${task.id}: $e\n$st');
      }
    }
    for (final dep in result.dependencies) {
      try {
        await sync.upsertDependency(dep);
      } catch (e, st) {
        debugPrint('Failed to sync dependency ${dep.id}: $e\n$st');
      }
    }
  }

  /// Local write already succeeded; cloud failures must not roll that back.
  /// Returns false when the cloud write did not confirm.
  Future<bool> _syncProject(Project project) async {
    try {
      await sync.upsertProject(project);
      return true;
    } catch (e, st) {
      debugPrint('Failed to sync project ${project.id}: $e\n$st');
      return false;
    }
  }

  Future<Project> createProject({required String name}) async {
    final project = await repository.createProject(name: name);
    await _syncProject(project);
    return project;
  }

  Future<Project> createTemplate({required String name}) async {
    final project = await repository.createTemplate(name: name);
    final synced = await _syncProject(project);
    if (!synced) {
      try {
        await sync.pushAllLocal();
      } catch (e, st) {
        debugPrint('pushAllLocal after createTemplate failed: $e\n$st');
      }
    }
    return project;
  }

  Future<Project> saveProjectAsTemplate(
    String projectId, {
    String? name,
  }) async {
    final result = await repository.duplicateProjectStructure(
      sourceProjectId: projectId,
      asTemplate: true,
      name: name,
      loadTasks: taskRepository.getByProject,
      loadDependencies: taskRepository.getDependencies,
    );
    assert(result.project.isTemplate, 'Save as Template must set isTemplate');
    // Project row first (with is_template=true), then children, then full push.
    final synced = await _syncProject(result.project);
    if (!synced) {
      try {
        await sync.pushAllLocal();
      } catch (e, st) {
        debugPrint('pushAllLocal after saveAsTemplate project failed: $e\n$st');
      }
    }
    for (final task in result.tasks) {
      try {
        await sync.upsertTask(task);
      } catch (e, st) {
        debugPrint('Failed to sync task ${task.id}: $e\n$st');
      }
    }
    for (final dep in result.dependencies) {
      try {
        await sync.upsertDependency(dep);
      } catch (e, st) {
        debugPrint('Failed to sync dependency ${dep.id}: $e\n$st');
      }
    }
    try {
      await sync.pushAllLocal();
    } catch (e, st) {
      debugPrint('pushAllLocal after saveAsTemplate failed: $e\n$st');
    }
    return result.project;
  }

  Future<Project> deployTemplate(
    String templateId, {
    String? name,
  }) async {
    final result = await repository.duplicateProjectStructure(
      sourceProjectId: templateId,
      asTemplate: false,
      name: name,
      loadTasks: taskRepository.getByProject,
      loadDependencies: taskRepository.getDependencies,
    );
    await _syncDuplicateResult(result);
    return result.project;
  }

  Future<void> deleteProject(String projectId) async {
    final taskIds = await repository.deleteProject(projectId);
    for (final taskId in taskIds) {
      await reminders.cancelTask(taskId);
    }
    await sync.deleteProject(projectId);
  }

  Future<void> saveProject(Project project) async {
    await repository.upsert(project);
    await _syncProject(project);
  }

  Future<({Project? project, SubProjectLinkResult result})> createSubProject({
    required String parentProjectId,
    required String linkedTaskId,
    required SubProjectLinkRole role,
    required String name,
  }) async {
    final result = await repository.createSubProject(
      parentProjectId: parentProjectId,
      linkedTaskId: linkedTaskId,
      role: role,
      name: name,
    );
    if (result.project != null) {
      await sync.upsertProject(result.project!);
    }
    return result;
  }

  Future<SubProjectLinkResult> linkSubProject({
    required String subProjectId,
    required String parentProjectId,
    required String linkedTaskId,
    required SubProjectLinkRole role,
  }) async {
    final result = await repository.linkSubProject(
      subProjectId: subProjectId,
      parentProjectId: parentProjectId,
      linkedTaskId: linkedTaskId,
      role: role,
    );
    if (result == SubProjectLinkResult.success) {
      final project = await repository.getById(subProjectId);
      if (project != null) await sync.upsertProject(project);
    }
    return result;
  }

  Future<void> unlinkSubProject(String subProjectId) async {
    await repository.unlinkSubProject(subProjectId);
    final project = await repository.getById(subProjectId);
    if (project != null) await sync.upsertProject(project);
  }
}

final tagActionsProvider = Provider<TagActions>((ref) {
  return TagActions(
    repository: ref.watch(tagRepositoryProvider),
    sync: ref.watch(cloudSyncProvider),
  );
});

class TagActions {
  TagActions({
    required this.repository,
    required this.sync,
  });

  final TagRepository repository;
  final CloudSync sync;

  Future<Tag> createTag({
    required String name,
    required int colorValue,
  }) async {
    final tag = await repository.createTag(name: name, colorValue: colorValue);
    await sync.upsertTag(tag);
    return tag;
  }

  Future<void> updateTag(Tag tag) async {
    await repository.upsert(tag);
    await sync.upsertTag(tag);
  }

  Future<void> deleteTag(String tagId) async {
    await repository.deleteTag(tagId);
    await sync.deleteTag(tagId);
  }
}

final taskActionsProvider = Provider<TaskActions>((ref) {
  return TaskActions(
    repository: ref.watch(taskRepositoryProvider),
    projectRepository: ref.watch(projectRepositoryProvider),
    reminders: ref.watch(taskReminderProvider),
    locationResolver: ref.watch(locationResolverProvider),
    sync: ref.watch(cloudSyncProvider),
    magic: ref.watch(magicTodoServiceProvider),
    readSpiciness: () => ref.read(spicinessProvider),
    setGenerating: (taskId, generating) =>
        ref.read(magicGeneratingIdsProvider.notifier).setGenerating(
              taskId,
              generating,
            ),
    currentUserId: () => ref.read(authUserProvider)?.id,
  );
});

/// Outcome of Magic breakdown + refine for UI messaging.
class MagicBreakdownResult {
  const MagicBreakdownResult({
    required this.steps,
    required this.deletedCount,
    required this.summary,
  });

  final List<Task> steps;
  final int deletedCount;
  final String summary;
}

class TaskActions {
  TaskActions({
    required this.repository,
    required this.projectRepository,
    required this.reminders,
    required this.locationResolver,
    required this.sync,
    required this.magic,
    required this.readSpiciness,
    required this.setGenerating,
    required this.currentUserId,
  });

  final TaskRepository repository;
  final ProjectRepository projectRepository;
  final TaskReminderService reminders;
  final LocationResolver locationResolver;
  final CloudSync sync;
  final MagicTodoClient magic;
  final int Function() readSpiciness;
  final void Function(String taskId, bool generating) setGenerating;
  final String? Function() currentUserId;

  Future<Task> _withResolvedLocation(Task task) async {
    final location = task.location?.trim();
    if (location == null || location.isEmpty) {
      return task.copyWith(
        clearLocation: true,
        clearCoordinates: true,
        locationNotified: false,
      );
    }

    final sameLabel = task.location?.trim() == location && task.hasCoordinates;
    if (sameLabel) return task;

    final point = await locationResolver.resolve(location);
    if (point == null) {
      return task.copyWith(
        location: location,
        clearCoordinates: true,
        locationNotified: false,
      );
    }
    return task.copyWith(
      location: location,
      latitude: point.latitude,
      longitude: point.longitude,
      locationNotified: false,
    );
  }

  /// Returns false when completion is blocked by unfinished prerequisites,
  /// when the task is a sub-project gate, when the task belongs to a template,
  /// or when another team member is assigned.
  Future<bool> setCompleted(String taskId, bool isCompleted) async {
    final existing = await repository.getById(taskId);
    if (existing == null) return false;
    final project = await projectRepository.getById(existing.projectId);
    if (project?.isTemplate == true) return false;

    final ok = await repository.setCompleted(
      taskId,
      isCompleted,
      currentUserId: currentUserId(),
    );
    if (!ok) return false;

    var task = await repository.getById(taskId);
    if (task != null) {
      await reminders.syncTask(task);
      await sync.upsertTask(task);
    } else {
      await reminders.cancelTask(taskId);
    }

    if (isCompleted) {
      final autoCompleted = await repository.syncSubProjectGateCompletion();
      for (final gateTaskId in autoCompleted) {
        final gateTask = await repository.getById(gateTaskId);
        if (gateTask != null) {
          await reminders.syncTask(gateTask);
          await sync.upsertTask(gateTask);
        }
      }
    }

    return true;
  }

  Future<void> saveTask(Task task) async {
    var resolved = await _withResolvedLocation(task);
    final project = await projectRepository.getById(resolved.projectId);
    if (project?.isTemplate == true) {
      resolved = resolved.copyWith(isCompleted: false);
    }
    await repository.upsert(resolved);
    await reminders.syncTask(resolved);
    await sync.upsertTask(resolved);
  }

  Future<Task> createTask({
    required String projectId,
    required String title,
    String? notes,
    DateTime? dueAt,
    String? delegate,
    String? assigneeUserId,
    String? location,
    int? colorValue,
    double positionX = 80,
    double positionY = 80,
    List<String> tagIds = const [],
  }) async {
    var created = await repository.createTask(
      projectId: projectId,
      title: title,
      notes: notes,
      dueAt: dueAt,
      delegate: delegate,
      assigneeUserId: assigneeUserId,
      location: location,
      colorValue: colorValue,
      positionX: positionX,
      positionY: positionY,
      tagIds: tagIds,
    );
    created = await _withResolvedLocation(created);
    await repository.upsert(created);
    await reminders.syncTask(created);
    await sync.upsertTask(created);
    return created;
  }

  Future<Task> createDependentTask({
    required Task parent,
    String title = 'New task',
  }) async {
    final child = await repository.createDependentTask(
      parent: parent,
      title: title,
    );
    await reminders.syncTask(child);
    await sync.upsertTask(child);
    final deps = await repository.getDependencies();
    final created = deps.where(
      (d) => d.fromTaskId == parent.id && d.toTaskId == child.id,
    );
    for (final dep in created) {
      await sync.upsertDependency(dep);
    }
    return child;
  }

  Future<Task> createPrerequisiteTask({
    required Task child,
    String title = 'New task',
  }) async {
    final father = await repository.createPrerequisiteTask(
      child: child,
      title: title,
    );
    await reminders.syncTask(father);
    await sync.upsertTask(father);
    final deps = await repository.getDependencies();
    final created = deps.where(
      (d) => d.fromTaskId == father.id && d.toTaskId == child.id,
    );
    for (final dep in created) {
      await sync.upsertDependency(dep);
    }
    return father;
  }

  Future<List<Task>> createMagicPrerequisites({
    required Task goal,
    required List<MagicTodoStep> steps,
  }) async {
    final created = await repository.createMagicPrerequisites(
      goal: goal,
      steps: steps,
    );
    final stepIds = created.map((s) => s.id).toSet();
    final deps = await repository.getDependencies();
    for (final step in created) {
      await reminders.syncTask(step);
      await sync.upsertTask(step);
    }
    for (final dep in deps) {
      if (stepIds.contains(dep.fromTaskId)) {
        await sync.upsertDependency(dep);
      }
    }
    return created;
  }

  /// AI-powered breakdown + refine: DAG lineage (linear or parallel), then cleanup.
  Future<MagicBreakdownResult> magicBreakdown(Task task) async {
    final title = task.title.trim();
    if (title.isEmpty) {
      throw MagicTodoException('Task needs a title before Magic breakdown');
    }

    final notes = task.notes?.trim();
    final taskText = (notes == null || notes.isEmpty)
        ? title
        : '$title\n\n$notes';

    setGenerating(task.id, true);
    try {
      final steps = await magic.breakdown(
        taskText: taskText,
        spiciness: readSpiciness(),
      );
      final created = await createMagicPrerequisites(goal: task, steps: steps);
      final refined = await _refineMagicLineage(goal: task, candidates: created);
      return refined;
    } finally {
      setGenerating(task.id, false);
    }
  }

  Future<MagicBreakdownResult> _refineMagicLineage({
    required Task goal,
    required List<Task> candidates,
  }) async {
    if (candidates.isEmpty) {
      return const MagicBreakdownResult(
        steps: [],
        deletedCount: 0,
        summary: 'No Magic steps created',
      );
    }

    final projectTasks = (await repository.getAll())
        .where((t) => t.projectId == goal.projectId)
        .toList();
    final deps = await repository.getDependencies();
    final projectIds = projectTasks.map((t) => t.id).toSet();

    final tasksPayload = projectTasks
        .map(
          (t) => {
            'id': t.id,
            'title': t.title,
            'notes': t.notes ?? '',
            'isGoal': t.id == goal.id,
            'isCandidate': candidates.any((c) => c.id == t.id),
          },
        )
        .toList();
    final depsPayload = [
      for (final d in deps)
        if (projectIds.contains(d.fromTaskId) &&
            projectIds.contains(d.toTaskId))
          {
            'fromTaskId': d.fromTaskId,
            'toTaskId': d.toTaskId,
          },
    ];

    MagicRefinePlan plan;
    try {
      plan = await magic.refine(
        goalId: goal.id,
        candidateIds: candidates.map((c) => c.id).toList(),
        tasks: tasksPayload,
        dependencies: depsPayload,
      );
    } on MagicTodoException catch (e) {
      return MagicBreakdownResult(
        steps: candidates,
        deletedCount: 0,
        summary: 'Magic steps added (refine skipped: ${e.message})',
      );
    }

    final candidateIds = candidates.map((c) => c.id).toSet();
    final toDelete = plan.deleteTaskIds
        .where(candidateIds.contains)
        .where((id) => id != goal.id)
        .toSet();

    for (final id in toDelete) {
      await deleteTask(id);
    }

    final remainingCandidates =
        candidates.where((c) => !toDelete.contains(c.id)).toList();
    final aliveIds = {
      for (final t in await repository.getAll())
        if (t.projectId == goal.projectId) t.id,
    };

    var edges = <MagicRefineEdge>[];
    final edgeSeen = <String>{};
    for (final edge in plan.edges) {
      if (toDelete.contains(edge.fromTaskId) ||
          toDelete.contains(edge.toTaskId)) {
        continue;
      }
      if (!aliveIds.contains(edge.fromTaskId) ||
          !aliveIds.contains(edge.toTaskId)) {
        continue;
      }
      if (edge.fromTaskId == edge.toTaskId) continue;
      final key = '${edge.fromTaskId}->${edge.toTaskId}';
      if (!edgeSeen.add(key)) continue;
      edges.add(edge);
    }

    // Fallback: keep a linear chain if refine returned no usable edges.
    if (edges.isEmpty) {
      final ordered = remainingCandidates.map((c) => c.id).toList();
      for (var i = 0; i < ordered.length; i++) {
        final fromId = ordered[i];
        final toId = i + 1 < ordered.length ? ordered[i + 1] : goal.id;
        edges.add(MagicRefineEdge(fromTaskId: fromId, toTaskId: toId));
      }
    }

    final rewireIds = {
      ...candidateIds,
      goal.id,
      for (final e in edges) ...[e.fromTaskId, e.toTaskId],
    };
    final currentDeps = await repository.getDependencies();
    for (final dep in currentDeps) {
      final touchesCandidates = candidateIds.contains(dep.fromTaskId) ||
          candidateIds.contains(dep.toTaskId);
      final bothInRewire = rewireIds.contains(dep.fromTaskId) &&
          rewireIds.contains(dep.toTaskId);
      if (touchesCandidates && bothInRewire) {
        await unlinkDependency(
          fromTaskId: dep.fromTaskId,
          toTaskId: dep.toTaskId,
        );
      }
    }

    for (final edge in plan.reverseEdges) {
      if (toDelete.contains(edge.fromTaskId) ||
          toDelete.contains(edge.toTaskId)) {
        continue;
      }
      await reverseDependency(
        fromTaskId: edge.fromTaskId,
        toTaskId: edge.toTaskId,
      );
    }

    for (final edge in edges) {
      await linkDependency(
        fromTaskId: edge.fromTaskId,
        toTaskId: edge.toTaskId,
      );
    }

    // Layout remaining Magic candidates by graph depth, spreading siblings.
    const rowGap = 130.0;
    const colGap = 220.0;
    final remainingIds = remainingCandidates.map((c) => c.id).toSet();
    final depth = <String, int>{
      for (final id in remainingIds) id: 0,
    };
    var changed = true;
    var guard = 0;
    while (changed && guard < remainingIds.length + 2) {
      changed = false;
      guard++;
      for (final edge in edges) {
        if (!remainingIds.contains(edge.toTaskId)) continue;
        final fromDepth = remainingIds.contains(edge.fromTaskId)
            ? (depth[edge.fromTaskId] ?? 0)
            : 0;
        final next = fromDepth + (remainingIds.contains(edge.fromTaskId) ? 1 : 0);
        final cur = depth[edge.toTaskId] ?? 0;
        if (next > cur) {
          depth[edge.toTaskId] = next;
          changed = true;
        }
      }
    }
    final maxDepth =
        depth.values.fold<int>(0, (a, b) => a > b ? a : b);
    final byDepth = <int, List<String>>{};
    for (final id in remainingIds) {
      byDepth.putIfAbsent(depth[id] ?? 0, () => []).add(id);
    }
    for (final entry in byDepth.entries) {
      final level = entry.key;
      final ids = entry.value;
      final y = (goal.positionY - (maxDepth - level + 1) * rowGap)
          .clamp(0.0, 5000.0);
      final startX = goal.positionX - ((ids.length - 1) * colGap) / 2;
      for (var k = 0; k < ids.length; k++) {
        await updatePosition(
          ids[k],
          positionX: (startX + k * colGap).clamp(0.0, 5000.0),
          positionY: y,
        );
      }
    }

    final remaining = <Task>[];
    for (final c in remainingCandidates) {
      final task = await repository.getById(c.id);
      if (task != null) remaining.add(task);
    }

    return MagicBreakdownResult(
      steps: remaining,
      deletedCount: toDelete.length,
      summary: plan.summary,
    );
  }

  /// Inserts a new task between an existing parent → child edge.
  Future<Task?> insertTaskBetween({
    required String fromTaskId,
    required String toTaskId,
    String title = 'New task',
  }) async {
    final mid = await repository.insertTaskBetween(
      fromTaskId: fromTaskId,
      toTaskId: toTaskId,
      title: title,
    );
    if (mid == null) return null;

    await reminders.syncTask(mid);
    await sync.upsertTask(mid);
    await sync.deleteDependency(fromTaskId: fromTaskId, toTaskId: toTaskId);

    final deps = await repository.getDependencies();
    for (final dep in deps) {
      final isParentToMid =
          dep.fromTaskId == fromTaskId && dep.toTaskId == mid.id;
      final isMidToChild =
          dep.fromTaskId == mid.id && dep.toTaskId == toTaskId;
      if (isParentToMid || isMidToChild) {
        await sync.upsertDependency(dep);
      }
    }
    return mid;
  }

  Future<void> deleteTask(String taskId) async {
    await repository.deleteTask(taskId);
    await reminders.cancelTask(taskId);
    await sync.deleteTask(taskId);
  }

  Future<void> updatePosition(
    String taskId, {
    required double positionX,
    required double positionY,
  }) async {
    await repository.updatePosition(
      taskId,
      positionX: positionX,
      positionY: positionY,
    );
    final task = await repository.getById(taskId);
    if (task != null) await sync.upsertTask(task);
  }

  Future<void> updatePositions(
    Map<String, ({double positionX, double positionY})> positions,
  ) async {
    await repository.updatePositions(positions);
    for (final taskId in positions.keys) {
      final task = await repository.getById(taskId);
      if (task != null) await sync.upsertTask(task);
    }
  }

  /// Father → child dependency. Child cannot be focused until father is done.
  Future<LinkResult> linkDependency({
    required String fromTaskId,
    required String toTaskId,
  }) async {
    final result = await repository.linkDependency(
      fromTaskId: fromTaskId,
      toTaskId: toTaskId,
    );
    if (result != LinkResult.ok) return result;
    final deps = await repository.getDependencies();
    final created = deps.where(
      (d) => d.fromTaskId == fromTaskId && d.toTaskId == toTaskId,
    );
    for (final dep in created) {
      await sync.upsertDependency(dep);
    }
    return LinkResult.ok;
  }

  Future<void> unlinkDependency({
    required String fromTaskId,
    required String toTaskId,
  }) async {
    await repository.unlinkDependency(
      fromTaskId: fromTaskId,
      toTaskId: toTaskId,
    );
    await sync.deleteDependency(fromTaskId: fromTaskId, toTaskId: toTaskId);
  }

  Future<LinkResult> reverseDependency({
    required String fromTaskId,
    required String toTaskId,
  }) async {
    final result = await repository.reverseDependency(
      fromTaskId: fromTaskId,
      toTaskId: toTaskId,
    );
    if (result != LinkResult.ok) return result;

    await sync.deleteDependency(fromTaskId: fromTaskId, toTaskId: toTaskId);
    final deps = await repository.getDependencies();
    final created = deps.where(
      (d) => d.fromTaskId == toTaskId && d.toTaskId == fromTaskId,
    );
    for (final dep in created) {
      await sync.upsertDependency(dep);
    }
    for (final taskId in [fromTaskId, toTaskId]) {
      final task = await repository.getById(taskId);
      if (task != null) await sync.upsertTask(task);
    }
    return LinkResult.ok;
  }
}
