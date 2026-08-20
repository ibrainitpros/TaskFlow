import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/data/repositories/project_repository.dart';
import 'package:taskflow/data/sync/cloud_sync_service.dart';

import 'support/memory_database.dart';

/// Records project upserts so tests can assert local templates are pushed.
class RecordingCloudSync implements CloudSync {
  final upsertedProjects = <Project>[];

  @override
  Future<void> upsertProject(Project project) async {
    upsertedProjects.add(project);
  }

  @override
  Future<void> deleteProject(String projectId) async {}

  @override
  Future<void> upsertTag(Tag tag) async {}

  @override
  Future<void> deleteTag(String tagId) async {}

  @override
  Future<void> upsertTask(Task task) async {}

  @override
  Future<void> deleteTask(String taskId) async {}

  @override
  Future<void> upsertDependency(TaskDependency dependency) async {}

  @override
  Future<void> deleteDependency({
    required String fromTaskId,
    required String toTaskId,
  }) async {}

  @override
  Future<void> pushAllLocal() async {}
}

void main() {
  test('createTemplate persists isTemplate locally for later cloud push',
      () async {
    final db = openMemoryDatabase();
    addTearDown(db.close);
    final projects = ProjectRepository(db);
    final sync = RecordingCloudSync();

    final template = await projects.createTemplate(name: 'Weekly Ritual');
    await sync.upsertProject(template);

    expect(template.isTemplate, isTrue);
    expect(sync.upsertedProjects.single.isTemplate, isTrue);

    final reloaded = await projects.getById(template.id);
    expect(reloaded, isNotNull);
    expect(reloaded!.isTemplate, isTrue);
    expect(reloaded.name, 'Weekly Ritual');
  });

  test('save as template duplicate has isTemplate true for cloud upsert',
      () async {
    final db = openMemoryDatabase();
    addTearDown(db.close);
    final projects = ProjectRepository(db);
    final sync = RecordingCloudSync();

    final source = await projects.createProject(name: 'Launch Plan');
    final result = await projects.duplicateProjectStructure(
      sourceProjectId: source.id,
      asTemplate: true,
      name: 'Launch Plan Template',
      loadTasks: (_) async => const <Task>[],
      loadDependencies: () async => const <TaskDependency>[],
    );

    expect(result.project.isTemplate, isTrue);
    expect(source.isTemplate, isFalse);

    await sync.upsertProject(result.project);
    expect(sync.upsertedProjects.single.isTemplate, isTrue);
    expect(sync.upsertedProjects.single.id, isNot(source.id));
  });
}
