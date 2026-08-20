import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/data/repositories/project_repository.dart';
import 'package:taskflow/data/repositories/task_repository.dart';

import 'support/memory_database.dart';

void main() {
  late ProjectRepository projects;
  late TaskRepository tasks;
  late dynamic db;

  setUp(() {
    db = openMemoryDatabase();
    projects = ProjectRepository(db);
    tasks = TaskRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<({Project main, Task gate, Project sub})> _setupParentGate() async {
    final main = await projects.createProject(name: 'Main');
    final gate = await tasks.createTask(
      projectId: main.id,
      title: 'Plan phase',
    );
    final created = await projects.createSubProject(
      parentProjectId: main.id,
      linkedTaskId: gate.id,
      role: SubProjectLinkRole.parentGate,
      name: 'Plan details',
    );
    expect(created.result, SubProjectLinkResult.success);
    return (main: main, gate: gate, sub: created.project!);
  }

  test('manual gate completion is rejected', () async {
    final setup = await _setupParentGate();
    final ok = await tasks.setCompleted(setup.gate.id, true);
    expect(ok, isFalse);
  });

  test('completing sub-project auto-completes gate task', () async {
    final setup = await _setupParentGate();
    final subTask = await tasks.createTask(
      projectId: setup.sub.id,
      title: 'Step 1',
    );

    await tasks.setCompleted(subTask.id, true);
    final synced = await tasks.syncSubProjectGateCompletion();

    expect(synced, contains(setup.gate.id));
    final gate = await tasks.getById(setup.gate.id);
    expect(gate?.isCompleted, isTrue);
  });

  test('linkSubProject rejects template projects', () async {
    final main = await projects.createProject(name: 'Main');
    final gate = await tasks.createTask(projectId: main.id, title: 'Gate');
    final template = await projects.createTemplate(name: 'Template');

    final result = await projects.linkSubProject(
      subProjectId: template.id,
      parentProjectId: main.id,
      linkedTaskId: gate.id,
      role: SubProjectLinkRole.childGate,
    );

    expect(result, SubProjectLinkResult.templateNotAllowed);
  });
}
