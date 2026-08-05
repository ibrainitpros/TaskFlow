import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  // Recompute when tasks/deps change.
  ref.watch(tasksProvider);
  ref.watch(dependenciesProvider);
  return ref.read(taskRepositoryProvider).computeNavCounts();
});
