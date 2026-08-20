import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/database/app_database.dart';
import 'package:taskflow/data/repositories/task_repository.dart';
import 'package:taskflow/data/seed/seed_data.dart';

import 'support/memory_database.dart';

void main() {
  late AppDatabase db;
  late TaskRepository repo;

  setUp(() async {
    db = openMemoryDatabase();
    await SeedData(db).seed();
    repo = TaskRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('createTask adds a task to a project', () async {
    final before = await repo.getAll();
    final created = await repo.createTask(
      projectId: SeedIds.houseParty,
      title: 'Order balloons',
      location: 'Party Store',
    );
    final after = await repo.getAll();

    expect(created.title, 'Order balloons');
    expect(created.projectId, SeedIds.houseParty);
    expect(after.length, before.length + 1);
  });

  test('createDependentTask links parent to child', () async {
    final parent =
        (await repo.getAll()).firstWhere((t) => t.id == 'sv-take-vacation');
    final child = await repo.createDependentTask(
      parent: parent,
      title: 'Pack sunscreen',
    );
    final deps = await repo.getDependencies();

    expect(child.projectId, parent.projectId);
    expect(
      deps.any((d) => d.fromTaskId == parent.id && d.toTaskId == child.id),
      isTrue,
    );
  });

  test('createPrerequisiteTask links father to child', () async {
    final child =
        (await repo.getAll()).firstWhere((t) => t.id == 'sv-take-vacation');
    final father = await repo.createPrerequisiteTask(
      child: child,
      title: 'Get bread',
    );
    final deps = await repo.getDependencies();

    expect(father.projectId, child.projectId);
    expect(
      deps.any((d) => d.fromTaskId == father.id && d.toTaskId == child.id),
      isTrue,
    );
  });

  test('setCompleted rejects blocked child until fathers are done', () async {
    final child = await repo.createTask(
      projectId: SeedIds.houseParty,
      title: 'Make sandwich',
    );
    final bread = await repo.createPrerequisiteTask(
      child: child,
      title: 'Get bread',
    );
    await repo.createPrerequisiteTask(
      child: child,
      title: 'Get cheese',
    );

    final blocked = await repo.blockedTaskIds();
    expect(blocked.contains(child.id), isTrue);

    final rejected = await repo.setCompleted(child.id, true);
    expect(rejected, isFalse);
    expect((await repo.getById(child.id))!.isCompleted, isFalse);

    await repo.setCompleted(bread.id, true);
    final stillBlocked = await repo.blockedTaskIds();
    expect(stillBlocked.contains(child.id), isTrue);

    final cheese = (await repo.getDependencies())
        .firstWhere(
          (d) => d.toTaskId == child.id && d.fromTaskId != bread.id,
        )
        .fromTaskId;
    await repo.setCompleted(cheese, true);

    final ok = await repo.setCompleted(child.id, true);
    expect(ok, isTrue);
    expect((await repo.getById(child.id))!.isCompleted, isTrue);
  });

  test('setCompleted rejects grandchild when grandparent is undone', () async {
    final leaf = await repo.createTask(
      projectId: SeedIds.houseParty,
      title: 'Leaf',
    );
    final mid = await repo.createPrerequisiteTask(
      child: leaf,
      title: 'Mid',
    );
    final top = await repo.createPrerequisiteTask(
      child: mid,
      title: 'Top',
    );

    await repo.setCompleted(top.id, true);
    await repo.setCompleted(mid.id, true);
    expect(await repo.setCompleted(leaf.id, true), isTrue);

    // Undoing top must re-block leaf even though mid is still done.
    await repo.setCompleted(top.id, false);
    await repo.setCompleted(leaf.id, false);

    final blocked = await repo.blockedTaskIds();
    expect(blocked.contains(mid.id), isTrue);
    expect(blocked.contains(leaf.id), isTrue);
    expect(await repo.setCompleted(leaf.id, true), isFalse);

    // Only the top incomplete level may be marked done again.
    expect(await repo.setCompleted(top.id, true), isTrue);
    expect(await repo.setCompleted(leaf.id, true), isTrue);
  });

  test('deleteTask removes task and its dependencies', () async {
    final parent = (await repo.getById('pm-script'))!;
    final child = await repo.createDependentTask(
      parent: parent,
      title: 'Temp linked',
    );

    await repo.deleteTask(child.id);

    expect(await repo.getById(child.id), isNull);
    final deps = await repo.getDependencies();
    expect(
      deps.any((d) => d.toTaskId == child.id || d.fromTaskId == child.id),
      isFalse,
    );
  });
}
