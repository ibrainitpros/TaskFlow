import 'package:flutter_test/flutter_test.dart';

import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/data/sync/supabase_mappers.dart';

void main() {
  test('project mapper round-trips sub-project fields', () {
    final project = Project(
      id: 'p1',
      name: 'Demo',
      sortOrder: 2,
      createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
      isHidden: true,
      vaultCiphertext: 'v1:test',
      isTemplate: true,
      parentProjectId: 'parent',
      linkedTaskId: 'task-1',
      linkRole: SubProjectLinkRole.parentGate,
    );
    final row = SupabaseMappers.projectToRow(project, 'user-1');
    expect(row['parent_project_id'], 'parent');
    expect(row['linked_task_id'], 'task-1');
    expect(row['link_role'], 0);
    final back = SupabaseMappers.projectFromRow(row);
    expect(back.parentProjectId, 'parent');
    expect(back.linkedTaskId, 'task-1');
    expect(back.linkRole, SubProjectLinkRole.parentGate);
  });

  test('project mapper round-trips', () {
    final project = Project(
      id: 'p1',
      name: 'Demo',
      sortOrder: 2,
      createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
      isHidden: true,
      vaultCiphertext: 'v1:test',
      isTemplate: true,
    );
    final row = SupabaseMappers.projectToRow(project, 'user-1');
    expect(row['user_id'], 'user-1');
    expect(row['is_hidden'], isTrue);
    expect(row['vault_ciphertext'], 'v1:test');
    expect(row['is_template'], isTrue);
    expect(row.containsKey('parent_project_id'), isFalse);
    expect(row.containsKey('linked_task_id'), isFalse);
    expect(row.containsKey('link_role'), isFalse);
    final back = SupabaseMappers.projectFromRow(row);
    expect(back.id, project.id);
    expect(back.name, project.name);
    expect(back.sortOrder, project.sortOrder);
    expect(back.isHidden, isTrue);
    expect(back.vaultCiphertext, 'v1:test');
    expect(back.isTemplate, isTrue);
  });

  test('task mapper round-trips with tags', () {
    final task = Task(
      id: 't1',
      projectId: 'p1',
      title: 'Buy milk',
      notes: '2%',
      isCompleted: true,
      dueAt: DateTime.utc(2026, 8, 1, 12),
      latitude: 1.5,
      longitude: -2.5,
      positionX: 10,
      positionY: 20,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 2),
      tagIds: const ['tag-a'],
    );
    final row = SupabaseMappers.taskToRow(task, 'user-1');
    final back = SupabaseMappers.taskFromRow(row, tagIds: const ['tag-a']);
    expect(back.title, 'Buy milk');
    expect(back.isCompleted, isTrue);
    expect(back.latitude, 1.5);
    expect(back.tagIds, ['tag-a']);
  });

  test('dependency mapper round-trips', () {
    const dep = TaskDependency(
      id: 'd1',
      fromTaskId: 'a',
      toTaskId: 'b',
    );
    final row = SupabaseMappers.dependencyToRow(dep, 'user-1');
    final back = SupabaseMappers.dependencyFromRow(row);
    expect(back.fromTaskId, 'a');
    expect(back.toTaskId, 'b');
  });
}
