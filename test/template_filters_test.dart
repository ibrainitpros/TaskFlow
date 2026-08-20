import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/database/app_database.dart';
import 'package:taskflow/data/repositories/task_repository.dart';
import 'package:taskflow/data/task_filters.dart';

import 'support/memory_database.dart';

void main() {
  test('template tasks are excluded from smart lists but visible in template nav',
      () async {
    final db = openMemoryDatabase();
    addTearDown(db.close);

    final tasks = TaskRepository(db);
    const templateProjectId = 'template-1';
    const regularProjectId = 'project-1';

    await db.into(db.projects).insertOnConflictUpdate(
          ProjectsCompanion.insert(
            id: templateProjectId,
            name: 'Template',
            isTemplate: const Value(true),
          ),
        );
    await db.into(db.projects).insertOnConflictUpdate(
          ProjectsCompanion.insert(
            id: regularProjectId,
            name: 'Project',
          ),
        );

    await tasks.createTask(
      projectId: templateProjectId,
      title: 'Template task',
    );
    await tasks.createTask(
      projectId: regularProjectId,
      title: 'Regular task',
    );

    final allTasks = await tasks.getAll();
    const templateIds = {templateProjectId};
    const projectIds = {templateProjectId, regularProjectId};

    final actual = TaskFilters.forNav(
      navId: 'actual',
      tasks: allTasks,
      blockedIds: const {},
      projectIds: projectIds,
      tagIds: const {},
      showCompleted: false,
      templateProjectIds: templateIds,
    );
    expect(actual.map((t) => t.title), ['Regular task']);

    final inTemplate = TaskFilters.forNav(
      navId: templateProjectId,
      tasks: allTasks,
      blockedIds: const {},
      projectIds: projectIds,
      tagIds: const {},
      showCompleted: false,
      templateProjectIds: templateIds,
    );
    expect(inTemplate.map((t) => t.title), ['Template task']);

    final counts = await tasks.computeNavCounts(
      tasks: allTasks,
      excludeProjectIds: templateIds,
    );
    expect(counts.byProject[templateProjectId], 1);
    expect(counts.actual, 1);
  });
}
