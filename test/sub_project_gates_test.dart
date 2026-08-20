import 'package:flutter_test/flutter_test.dart';

import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/data/sub_project_gates.dart';

void main() {
  group('SubProjectGates', () {
    test('parent gate blocks sub-project entry tasks until gate is active', () {
      const parentProjectId = 'main';
      const subProjectId = 'sub';
      const gateTaskId = 'gate';
      const entryTaskId = 'entry';

      final projects = [
        Project(
          id: parentProjectId,
          name: 'Main',
          createdAt: DateTime(2026),
        ),
        Project(
          id: subProjectId,
          name: 'Sub',
          createdAt: DateTime(2026),
          parentProjectId: parentProjectId,
          linkedTaskId: gateTaskId,
          linkRole: SubProjectLinkRole.parentGate,
        ),
      ];

      final tasks = [
        Task(
          id: 'prereq',
          projectId: parentProjectId,
          title: 'Prereq',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
        Task(
          id: gateTaskId,
          projectId: parentProjectId,
          title: 'Gate',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
        Task(
          id: entryTaskId,
          projectId: subProjectId,
          title: 'Entry',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      ];

      const deps = [
        TaskDependency(id: 'd1', fromTaskId: 'prereq', toTaskId: gateTaskId),
      ];

      final depBlocked = SubProjectGates.combinedBlockedTaskIds(
        tasks: tasks,
        dependencies: deps,
        projects: projects,
      );

      expect(depBlocked, contains(entryTaskId));
      expect(depBlocked, contains(gateTaskId));
    });

    test('parent gate unblocks entry tasks when gate is active', () {
      const parentProjectId = 'main';
      const subProjectId = 'sub';
      const gateTaskId = 'gate';
      const entryTaskId = 'entry';

      final projects = [
        Project(
          id: parentProjectId,
          name: 'Main',
          createdAt: DateTime(2026),
        ),
        Project(
          id: subProjectId,
          name: 'Sub',
          createdAt: DateTime(2026),
          parentProjectId: parentProjectId,
          linkedTaskId: gateTaskId,
          linkRole: SubProjectLinkRole.parentGate,
        ),
      ];

      final tasks = [
        Task(
          id: 'prereq',
          projectId: parentProjectId,
          title: 'Prereq',
          isCompleted: true,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
        Task(
          id: gateTaskId,
          projectId: parentProjectId,
          title: 'Gate',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
        Task(
          id: entryTaskId,
          projectId: subProjectId,
          title: 'Entry',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      ];

      const deps = [
        TaskDependency(id: 'd1', fromTaskId: 'prereq', toTaskId: gateTaskId),
      ];

      final blocked = SubProjectGates.combinedBlockedTaskIds(
        tasks: tasks,
        dependencies: deps,
        projects: projects,
      );

      expect(blocked, isNot(contains(entryTaskId)));
    });

    test('child gate does not gate sub-project start', () {
      const parentProjectId = 'main';
      const subProjectId = 'sub';
      const gateTaskId = 'gate';
      const entryTaskId = 'entry';

      final projects = [
        Project(
          id: parentProjectId,
          name: 'Main',
          createdAt: DateTime(2026),
        ),
        Project(
          id: subProjectId,
          name: 'Sub',
          createdAt: DateTime(2026),
          parentProjectId: parentProjectId,
          linkedTaskId: gateTaskId,
          linkRole: SubProjectLinkRole.childGate,
        ),
      ];

      final tasks = [
        Task(
          id: gateTaskId,
          projectId: parentProjectId,
          title: 'Gate',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
        Task(
          id: entryTaskId,
          projectId: subProjectId,
          title: 'Entry',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      ];

      final blocked = SubProjectGates.combinedBlockedTaskIds(
        tasks: tasks,
        dependencies: const [],
        projects: projects,
      );

      expect(blocked, isNot(contains(entryTaskId)));
    });

    test('isSubProjectComplete treats empty sub-project as complete', () {
      expect(
        SubProjectGates.isSubProjectComplete(
          subProjectId: 'sub',
          tasks: const [],
        ),
        isTrue,
      );
    });

    test('subProjectsReadyToCompleteGate finds completed sub-projects', () {
      const parentProjectId = 'main';
      const subProjectId = 'sub';
      const gateTaskId = 'gate';

      final projects = [
        Project(
          id: parentProjectId,
          name: 'Main',
          createdAt: DateTime(2026),
        ),
        Project(
          id: subProjectId,
          name: 'Sub',
          createdAt: DateTime(2026),
          parentProjectId: parentProjectId,
          linkedTaskId: gateTaskId,
          linkRole: SubProjectLinkRole.parentGate,
        ),
      ];

      final tasks = [
        Task(
          id: gateTaskId,
          projectId: parentProjectId,
          title: 'Gate',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
        Task(
          id: 't1',
          projectId: subProjectId,
          title: 'Done',
          isCompleted: true,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      ];

      final ready = SubProjectGates.subProjectsReadyToCompleteGate(
        projects: projects,
        tasks: tasks,
      );

      expect(ready, hasLength(1));
      expect(ready.first.id, subProjectId);
    });

    test('projectTree orders nested sub-projects by depth', () {
      final projects = [
        Project(id: 'a', name: 'A', sortOrder: 0, createdAt: DateTime(2026)),
        Project(
          id: 'b',
          name: 'B',
          sortOrder: 0,
          createdAt: DateTime(2026),
          parentProjectId: 'a',
        ),
        Project(
          id: 'c',
          name: 'C',
          sortOrder: 0,
          createdAt: DateTime(2026),
          parentProjectId: 'b',
        ),
        Project(id: 'z', name: 'Z', sortOrder: 1, createdAt: DateTime(2026)),
      ];

      final tree = SubProjectGates.projectTree(projects);
      expect(tree.map((e) => e.project.id).toList(), ['a', 'b', 'c', 'z']);
      expect(tree.map((e) => e.depth).toList(), [0, 1, 2, 0]);
    });
  });

  group('Project cycle detection', () {
    test('detects direct and indirect project cycles', () {
      final projects = [
        Project(id: 'a', name: 'A', createdAt: DateTime(2026)),
        Project(
          id: 'b',
          name: 'B',
          createdAt: DateTime(2026),
          parentProjectId: 'a',
        ),
        Project(
          id: 'c',
          name: 'C',
          createdAt: DateTime(2026),
          parentProjectId: 'b',
        ),
      ];

      expect(
        SubProjectGates.wouldCreateProjectCycle(
          parentId: 'c',
          childId: 'a',
          projects: projects,
        ),
        isTrue,
      );
      expect(
        SubProjectGates.wouldCreateProjectCycle(
          parentId: 'a',
          childId: 'c',
          projects: projects,
        ),
        isFalse,
      );
    });
  });
}
