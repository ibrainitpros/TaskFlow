import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/location/location_proximity_monitor.dart';
import '../core/location/location_resolver.dart';
import '../core/notifications/task_reminder_service.dart';
import 'database/app_database.dart';
import 'models/models.dart';
import 'repositories/project_repository.dart';
import 'repositories/tag_repository.dart';
import 'repositories/task_repository.dart';
import 'seed/seed_data.dart';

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

/// Completes when the database has been opened and seeded (if empty).
final databaseReadyProvider = FutureProvider<void>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  await SeedData(db).ensureSeeded();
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

final tagsProvider = StreamProvider<List<Tag>>((ref) {
  ref.watch(databaseReadyProvider);
  return ref.watch(tagRepositoryProvider).watchAll();
});

final tasksProvider = StreamProvider<List<Task>>((ref) {
  ref.watch(databaseReadyProvider);
  return ref.watch(taskRepositoryProvider).watchAll();
});

final dependenciesProvider = StreamProvider<List<TaskDependency>>((ref) {
  ref.watch(databaseReadyProvider);
  return ref.watch(taskRepositoryProvider).watchDependencies();
});

final navCountsProvider = FutureProvider<NavCounts>((ref) async {
  await ref.watch(databaseReadyProvider.future);
  ref.watch(tasksProvider);
  ref.watch(dependenciesProvider);
  return ref.read(taskRepositoryProvider).computeNavCounts();
});

final blockedTaskIdsProvider = Provider<Set<String>>((ref) {
  final tasks = ref.watch(tasksProvider).value ?? const [];
  final deps = ref.watch(dependenciesProvider).value ?? const [];
  final incomplete = {
    for (final t in tasks)
      if (!t.isCompleted) t.id,
  };
  final blocked = <String>{};
  for (final dep in deps) {
    if (incomplete.contains(dep.fromTaskId)) {
      blocked.add(dep.toTaskId);
    }
  }
  return blocked;
});

final projectActionsProvider = Provider<ProjectActions>((ref) {
  return ProjectActions(
    repository: ref.watch(projectRepositoryProvider),
    reminders: ref.watch(taskReminderProvider),
  );
});

class ProjectActions {
  ProjectActions({
    required this.repository,
    required this.reminders,
  });

  final ProjectRepository repository;
  final TaskReminderService reminders;

  Future<Project> createProject({required String name}) {
    return repository.createProject(name: name);
  }

  Future<void> deleteProject(String projectId) async {
    final taskIds = await repository.deleteProject(projectId);
    for (final taskId in taskIds) {
      await reminders.cancelTask(taskId);
    }
  }
}

final tagActionsProvider = Provider<TagActions>((ref) {
  return TagActions(repository: ref.watch(tagRepositoryProvider));
});

class TagActions {
  TagActions({required this.repository});

  final TagRepository repository;

  Future<Tag> createTag({
    required String name,
    required int colorValue,
  }) {
    return repository.createTag(name: name, colorValue: colorValue);
  }

  Future<void> updateTag(Tag tag) {
    return repository.upsert(tag);
  }

  Future<void> deleteTag(String tagId) {
    return repository.deleteTag(tagId);
  }
}

final taskActionsProvider = Provider<TaskActions>((ref) {
  return TaskActions(
    repository: ref.watch(taskRepositoryProvider),
    reminders: ref.watch(taskReminderProvider),
    locationResolver: ref.watch(locationResolverProvider),
  );
});

class TaskActions {
  TaskActions({
    required this.repository,
    required this.reminders,
    required this.locationResolver,
  });

  final TaskRepository repository;
  final TaskReminderService reminders;
  final LocationResolver locationResolver;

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

  /// Returns false when completion is blocked by unfinished prerequisites.
  Future<bool> setCompleted(String taskId, bool isCompleted) async {
    final ok = await repository.setCompleted(taskId, isCompleted);
    if (!ok) return false;

    final task = await repository.getById(taskId);
    if (task != null) {
      await reminders.syncTask(task);
    } else {
      await reminders.cancelTask(taskId);
    }
    return true;
  }

  Future<void> saveTask(Task task) async {
    final resolved = await _withResolvedLocation(task);
    await repository.upsert(resolved);
    await reminders.syncTask(resolved);
  }

  Future<Task> createTask({
    required String projectId,
    required String title,
    String? notes,
    DateTime? dueAt,
    String? delegate,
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
      location: location,
      colorValue: colorValue,
      positionX: positionX,
      positionY: positionY,
      tagIds: tagIds,
    );
    created = await _withResolvedLocation(created);
    await repository.upsert(created);
    await reminders.syncTask(created);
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
    return father;
  }

  Future<void> deleteTask(String taskId) async {
    await repository.deleteTask(taskId);
    await reminders.cancelTask(taskId);
  }

  Future<void> updatePosition(
    String taskId, {
    required double positionX,
    required double positionY,
  }) {
    return repository.updatePosition(
      taskId,
      positionX: positionX,
      positionY: positionY,
    );
  }

  Future<void> updatePositions(
    Map<String, ({double positionX, double positionY})> positions,
  ) {
    return repository.updatePositions(positions);
  }

  /// Father → child dependency. Child cannot be focused until father is done.
  Future<bool> linkDependency({
    required String fromTaskId,
    required String toTaskId,
  }) {
    return repository.linkDependency(
      fromTaskId: fromTaskId,
      toTaskId: toTaskId,
    );
  }

  Future<void> unlinkDependency({
    required String fromTaskId,
    required String toTaskId,
  }) {
    return repository.unlinkDependency(
      fromTaskId: fromTaskId,
      toTaskId: toTaskId,
    );
  }

  Future<bool> reverseDependency({
    required String fromTaskId,
    required String toTaskId,
  }) {
    return repository.reverseDependency(
      fromTaskId: fromTaskId,
      toTaskId: toTaskId,
    );
  }
}
