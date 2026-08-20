import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/database/app_database.dart';
import 'package:taskflow/data/repositories/project_repository.dart';
import 'package:taskflow/data/repositories/task_repository.dart';
import 'package:taskflow/data/seed/seed_data.dart';

import 'support/memory_database.dart';

void main() {
  late AppDatabase db;
  late ProjectRepository projects;
  late TaskRepository tasks;

  setUp(() async {
    db = openMemoryDatabase();
    await SeedData(db).seed();
    projects = ProjectRepository(db);
    tasks = TaskRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('save as template copies structure with all tasks unchecked', () async {
    final sourceId = SeedIds.summerVacation;
    final sourceTasks = await tasks.getByProject(sourceId);
    expect(sourceTasks, isNotEmpty);

    final completed = sourceTasks.first;
    await tasks.setCompleted(completed.id, true);

    final result = await projects.duplicateProjectStructure(
      sourceProjectId: sourceId,
      asTemplate: true,
      name: 'Vacation Template',
      loadTasks: tasks.getByProject,
      loadDependencies: tasks.getDependencies,
    );

    expect(result.project.isTemplate, isTrue);
    expect(result.project.name, 'Vacation Template');
    expect(result.tasks, isNotEmpty);
    expect(result.tasks.every((t) => !t.isCompleted), isTrue);
    expect(
      result.tasks.every((t) => t.projectId == result.project.id),
      isTrue,
    );

    final sourceDeps = (await tasks.getDependencies())
        .where(
          (d) =>
              sourceTasks.any((t) => t.id == d.fromTaskId) &&
              sourceTasks.any((t) => t.id == d.toTaskId),
        )
        .length;
    expect(result.dependencies.length, sourceDeps);
  });

  test('deploy template creates a regular project copy', () async {
    final template = await projects.createTemplate(name: 'Party Template');
    final t1 = await tasks.createTask(
      projectId: template.id,
      title: 'Buy snacks',
    );
    final t2 = await tasks.createDependentTask(
      parent: t1,
      title: 'Serve snacks',
    );
    expect(t2.projectId, template.id);

    final result = await projects.duplicateProjectStructure(
      sourceProjectId: template.id,
      asTemplate: false,
      name: 'House Party Copy',
      loadTasks: tasks.getByProject,
      loadDependencies: tasks.getDependencies,
    );

    expect(result.project.isTemplate, isFalse);
    expect(result.project.name, 'House Party Copy');
    expect(result.tasks.length, 2);
    expect(result.dependencies.length, 1);
    expect(
      result.dependencies.single.fromTaskId,
      isNot(equals(t1.id)),
    );
  });
}
