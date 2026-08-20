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

  test('setCompleted returns false for template tasks', () async {
    final template = await projects.createTemplate(name: 'Checklist');
    final task = await tasks.createTask(
      projectId: template.id,
      title: 'Step one',
    );

    final ok = await tasks.setCompleted(task.id, true);
    expect(ok, isFalse);

    final stored = await tasks.getById(task.id);
    expect(stored?.isCompleted, isFalse);
  });

  test('upsert strips completion on template tasks', () async {
    final template = await projects.createTemplate(name: 'Checklist');
    final task = await tasks.createTask(
      projectId: template.id,
      title: 'Step one',
    );

    await tasks.upsert(task.copyWith(isCompleted: true));

    final stored = await tasks.getById(task.id);
    expect(stored?.isCompleted, isFalse);
  });

  test('setCompleted works on regular project tasks', () async {
    final task = await tasks.createTask(
      projectId: SeedIds.houseParty,
      title: 'Regular task',
    );

    final ok = await tasks.setCompleted(task.id, true);
    expect(ok, isTrue);

    final stored = await tasks.getById(task.id);
    expect(stored?.isCompleted, isTrue);
  });
}
