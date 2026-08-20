import 'package:flutter_test/flutter_test.dart';

import 'package:taskflow/data/collaboration_permissions.dart';
import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/data/repositories/project_repository.dart';
import 'package:taskflow/data/repositories/task_repository.dart';
import 'package:taskflow/data/sync/supabase_mappers.dart';

import 'support/memory_database.dart';

void main() {
  group('CollaborationPermissions', () {
    final owned = Project(
      id: 'p1',
      name: 'Mine',
      createdAt: DateTime(2026),
      collaborationMode: CollaborationMode.viewComplete,
    );
    final shared = Project(
      id: 'p2',
      name: 'Shared',
      createdAt: DateTime(2026),
      ownerUserId: 'owner-1',
      collaborationMode: CollaborationMode.viewComplete,
    );

    test('owner can always assign and edit', () {
      expect(
        CollaborationPermissions.canAssign(
          project: owned,
          currentUserId: 'me',
        ),
        isTrue,
      );
      expect(
        CollaborationPermissions.canEditTasks(
          project: owned,
          currentUserId: 'me',
        ),
        isTrue,
      );
    });

    test('viewComplete members cannot assign or edit', () {
      expect(
        CollaborationPermissions.canAssign(
          project: shared,
          currentUserId: 'member-1',
        ),
        isFalse,
      );
      expect(
        CollaborationPermissions.canEditTasks(
          project: shared,
          currentUserId: 'member-1',
        ),
        isFalse,
      );
    });

    test('assignComplete members can assign but not edit', () {
      final project = shared.copyWith(
        collaborationMode: CollaborationMode.assignComplete,
      );
      expect(
        CollaborationPermissions.canAssign(
          project: project,
          currentUserId: 'member-1',
        ),
        isTrue,
      );
      expect(
        CollaborationPermissions.canEditTasks(
          project: project,
          currentUserId: 'member-1',
        ),
        isFalse,
      );
    });

    test('fullEdit members can assign and edit', () {
      final project = shared.copyWith(
        collaborationMode: CollaborationMode.fullEdit,
      );
      expect(
        CollaborationPermissions.canAssign(
          project: project,
          currentUserId: 'member-1',
        ),
        isTrue,
      );
      expect(
        CollaborationPermissions.canEditTasks(
          project: project,
          currentUserId: 'member-1',
        ),
        isTrue,
      );
    });
  });

  group('Task assignee completion', () {
    test('unassigned tasks can be completed by anyone', () {
      final task = Task(
        id: 't1',
        projectId: 'p1',
        title: 'Open',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      expect(task.canCompleteBy('anyone'), isTrue);
      expect(task.canCompleteBy(null), isTrue);
    });

    test('assigned tasks only by assignee', () {
      final task = Task(
        id: 't1',
        projectId: 'p1',
        title: 'Assigned',
        assigneeUserId: 'user-a',
        delegate: 'Alex',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      expect(task.canCompleteBy('user-a'), isTrue);
      expect(task.canCompleteBy('user-b'), isFalse);
      expect(task.canCompleteBy(null), isFalse);
    });

    test('repository enforces assignee on setCompleted', () async {
      final db = openMemoryDatabase();
      addTearDown(db.close);
      final projects = ProjectRepository(db);
      final tasks = TaskRepository(db);

      final project = await projects.createProject(name: 'Team');
      final task = await tasks.createTask(
        projectId: project.id,
        title: 'Do it',
        assigneeUserId: 'assignee-1',
        delegate: 'Assignee',
      );

      expect(
        await tasks.setCompleted(task.id, true, currentUserId: 'other'),
        isFalse,
      );
      expect(
        await tasks.setCompleted(task.id, true, currentUserId: 'assignee-1'),
        isTrue,
      );
    });
  });

  group('Supabase mappers collaboration', () {
    test('project round-trips collaboration mode and owner', () {
      final project = Project(
        id: 'p1',
        name: 'Shared',
        sortOrder: 1,
        createdAt: DateTime.utc(2026, 1, 2),
        collaborationMode: CollaborationMode.assignComplete,
        ownerUserId: 'owner-9',
      );
      final row = SupabaseMappers.projectToRow(project, 'owner-9');
      expect(row['collaboration_mode'], 'assign_complete');
      expect(row['user_id'], 'owner-9');

      final back = SupabaseMappers.projectFromRow(
        row,
        currentUserId: 'member-1',
      );
      expect(back.collaborationMode, CollaborationMode.assignComplete);
      expect(back.ownerUserId, 'owner-9');

      final asOwner = SupabaseMappers.projectFromRow(
        row,
        currentUserId: 'owner-9',
      );
      expect(asOwner.ownerUserId, isNull);
    });

    test('task round-trips assignee_user_id', () {
      final task = Task(
        id: 't1',
        projectId: 'p1',
        title: 'Assigned',
        assigneeUserId: 'user-2',
        delegate: 'Sam',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 2),
      );
      final row = SupabaseMappers.taskToRow(task, 'owner-1');
      expect(row['assignee_user_id'], 'user-2');
      expect(row['delegate'], 'Sam');
      final back = SupabaseMappers.taskFromRow(row);
      expect(back.assigneeUserId, 'user-2');
      expect(back.delegate, 'Sam');
    });
  });
}
