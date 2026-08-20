import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/dependency_graph.dart';
import 'package:taskflow/data/due_date_constraints.dart';
import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/data/repositories/task_repository.dart';
import 'package:taskflow/data/seed/seed_data.dart';

import 'support/memory_database.dart';

void main() {
  test('wouldCreateCycle detects loops', () {
    const deps = [
      TaskDependency(id: '1', fromTaskId: 'a', toTaskId: 'b'),
      TaskDependency(id: '2', fromTaskId: 'b', toTaskId: 'c'),
    ];
    expect(
      DependencyGraph.wouldCreateCycle(
        fromId: 'c',
        toId: 'a',
        dependencies: deps,
      ),
      isTrue,
    );
    expect(
      DependencyGraph.wouldCreateCycle(
        fromId: 'a',
        toId: 'c',
        dependencies: deps,
      ),
      isFalse,
    );
    expect(
      DependencyGraph.wouldCreateCycle(
        fromId: 'a',
        toId: 'a',
        dependencies: deps,
      ),
      isTrue,
    );
  });

  test('blockedTaskIds is transitive across the ancestor chain', () {
    final now = DateTime(2026, 1, 1);
    Task task(String id, {bool done = false}) => Task(
          id: id,
          projectId: 'p',
          title: id,
          isCompleted: done,
          createdAt: now,
          updatedAt: now,
        );
    const deps = [
      TaskDependency(id: '1', fromTaskId: 'a', toTaskId: 'b'),
      TaskDependency(id: '2', fromTaskId: 'b', toTaskId: 'c'),
    ];

    // Only the top incomplete level may be marked done.
    var blocked = DependencyGraph.blockedTaskIds(
      tasks: [task('a'), task('b'), task('c')],
      dependencies: deps,
    );
    expect(blocked, {'b', 'c'});

    // Completing A unlocks B only — C stays locked behind B.
    blocked = DependencyGraph.blockedTaskIds(
      tasks: [task('a', done: true), task('b'), task('c')],
      dependencies: deps,
    );
    expect(blocked, {'c'});

    // Undoing A while B is still done keeps C locked (transitive).
    blocked = DependencyGraph.blockedTaskIds(
      tasks: [task('a'), task('b', done: true), task('c')],
      dependencies: deps,
    );
    expect(blocked, {'b', 'c'});

    // Full chain done → nothing blocked.
    blocked = DependencyGraph.blockedTaskIds(
      tasks: [
        task('a', done: true),
        task('b', done: true),
        task('c', done: true),
      ],
      dependencies: deps,
    );
    expect(blocked, isEmpty);
  });

  test('linkDependency creates father→child and rejects cycles', () async {
    final db = openMemoryDatabase();
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);

    final ok = await repo.linkDependency(
      fromTaskId: 'sv-fleece',
      toTaskId: 'sv-gps',
    );
    expect(ok, LinkResult.ok);

    final deps = await repo.getDependencies();
    expect(
      deps.any(
        (d) => d.fromTaskId == 'sv-fleece' && d.toTaskId == 'sv-gps',
      ),
      isTrue,
    );

    // Existing: take-vacation → large-bag → fleece. Linking fleece → take-vacation cycles.
    final cycle = await repo.linkDependency(
      fromTaskId: 'sv-fleece',
      toTaskId: 'sv-take-vacation',
    );
    expect(cycle, LinkResult.duplicateOrCycle);

    final dup = await repo.linkDependency(
      fromTaskId: 'sv-fleece',
      toTaskId: 'sv-gps',
    );
    expect(dup, LinkResult.duplicateOrCycle);
  });

  test('child can also be father of another task', () async {
    final db = openMemoryDatabase();
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);

    // fleece is already child of large-bag; make fleece father of gps
    final mid = await repo.linkDependency(
      fromTaskId: 'sv-fleece',
      toTaskId: 'sv-gps',
    );
    expect(mid, LinkResult.ok);

    final blocked = await repo.blockedTaskIds();
    // gps blocked while fleece incomplete
    expect(blocked.contains('sv-gps'), isTrue);
  });

  test('reverseDependency swaps direction and positions', () async {
    final db = openMemoryDatabase();
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);

    final beforeFather = (await repo.getById('sv-large-bag'))!;
    final beforeChild = (await repo.getById('sv-fleece'))!;

    final ok = await repo.reverseDependency(
      fromTaskId: 'sv-large-bag',
      toTaskId: 'sv-fleece',
    );
    expect(ok, LinkResult.ok);

    final deps = await repo.getDependencies();
    expect(
      deps.any(
        (d) => d.fromTaskId == 'sv-large-bag' && d.toTaskId == 'sv-fleece',
      ),
      isFalse,
    );
    expect(
      deps.any(
        (d) => d.fromTaskId == 'sv-fleece' && d.toTaskId == 'sv-large-bag',
      ),
      isTrue,
    );

    final afterFormerFather = (await repo.getById('sv-large-bag'))!;
    final afterFormerChild = (await repo.getById('sv-fleece'))!;
    expect(afterFormerFather.positionX, beforeChild.positionX);
    expect(afterFormerFather.positionY, beforeChild.positionY);
    expect(afterFormerChild.positionX, beforeFather.positionX);
    expect(afterFormerChild.positionY, beforeFather.positionY);
  });

  test('insertTaskBetween splits parent→child into parent→mid→child', () async {
    final db = openMemoryDatabase();
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);

    final mid = await repo.insertTaskBetween(
      fromTaskId: 'sv-large-bag',
      toTaskId: 'sv-fleece',
      title: 'Pack mid-layer',
    );
    expect(mid, isNotNull);
    expect(mid!.title, 'Pack mid-layer');
    expect(mid.projectId, 'summer-vacation');

    final deps = await repo.getDependencies();
    expect(
      deps.any(
        (d) => d.fromTaskId == 'sv-large-bag' && d.toTaskId == 'sv-fleece',
      ),
      isFalse,
    );
    expect(
      deps.any(
        (d) => d.fromTaskId == 'sv-large-bag' && d.toTaskId == mid.id,
      ),
      isTrue,
    );
    expect(
      deps.any(
        (d) => d.fromTaskId == mid.id && d.toTaskId == 'sv-fleece',
      ),
      isTrue,
    );
  });

  test('insertTaskBetween returns null when edge is missing', () async {
    final db = openMemoryDatabase();
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);

    final mid = await repo.insertTaskBetween(
      fromTaskId: 'sv-fleece',
      toTaskId: 'sv-gps',
    );
    expect(mid, isNull);
  });

  test('unlinkDependency removes the edge', () async {
    final db = openMemoryDatabase();
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);

    await repo.unlinkDependency(
      fromTaskId: 'sv-large-bag',
      toTaskId: 'sv-fleece',
    );
    final deps = await repo.getDependencies();
    expect(
      deps.any(
        (d) => d.fromTaskId == 'sv-large-bag' && d.toTaskId == 'sv-fleece',
      ),
      isFalse,
    );
  });

  test('linkDependency rejects when parent due is after child due', () async {
    final db = openMemoryDatabase();
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);

    final later = DateTime(2026, 8, 10, 9);
    final earlier = DateTime(2026, 8, 1, 9);

    final parent = (await repo.getById('sv-fleece'))!;
    final child = (await repo.getById('sv-gps'))!;
    await repo.upsert(parent.copyWith(dueAt: later));
    await repo.upsert(child.copyWith(dueAt: earlier));

    final result = await repo.linkDependency(
      fromTaskId: 'sv-fleece',
      toTaskId: 'sv-gps',
    );
    expect(result, LinkResult.dueDateConflict);

    final deps = await repo.getDependencies();
    expect(
      deps.any(
        (d) => d.fromTaskId == 'sv-fleece' && d.toTaskId == 'sv-gps',
      ),
      isFalse,
    );
  });

  test('linkDependency accepts when parent due is before child due', () async {
    final db = openMemoryDatabase();
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);

    final earlier = DateTime(2026, 8, 1, 9);
    final later = DateTime(2026, 8, 10, 9);

    final parent = (await repo.getById('sv-fleece'))!;
    final child = (await repo.getById('sv-gps'))!;
    await repo.upsert(parent.copyWith(dueAt: earlier));
    await repo.upsert(child.copyWith(dueAt: later));

    final result = await repo.linkDependency(
      fromTaskId: 'sv-fleece',
      toTaskId: 'sv-gps',
    );
    expect(result, LinkResult.ok);
  });

  test('reverseDependency rejects due date conflict', () async {
    final db = openMemoryDatabase();
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);

    // large-bag → fleece exists and is valid (earlier → later).
    // Reverse would make fleece (later) parent of large-bag (earlier).
    final earlier = DateTime(2026, 8, 1, 9);
    final later = DateTime(2026, 8, 10, 9);
    final father = (await repo.getById('sv-large-bag'))!;
    final child = (await repo.getById('sv-fleece'))!;
    await repo.upsert(father.copyWith(dueAt: earlier));
    await repo.upsert(child.copyWith(dueAt: later));

    final result = await repo.reverseDependency(
      fromTaskId: 'sv-large-bag',
      toTaskId: 'sv-fleece',
    );
    expect(result, LinkResult.dueDateConflict);

    final deps = await repo.getDependencies();
    expect(
      deps.any(
        (d) => d.fromTaskId == 'sv-large-bag' && d.toTaskId == 'sv-fleece',
      ),
      isTrue,
    );
  });
}
