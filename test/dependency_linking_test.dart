import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/dependency_graph.dart';
import 'package:taskflow/data/database/app_database.dart';
import 'package:taskflow/data/database/connection.dart';
import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/data/repositories/task_repository.dart';
import 'package:taskflow/data/seed/seed_data.dart';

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

  test('linkDependency creates father→child and rejects cycles', () async {
    final db = AppDatabase.forTesting(openMemoryConnection());
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);

    final ok = await repo.linkDependency(
      fromTaskId: 'sv-fleece',
      toTaskId: 'sv-gps',
    );
    expect(ok, isTrue);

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
    expect(cycle, isFalse);

    final dup = await repo.linkDependency(
      fromTaskId: 'sv-fleece',
      toTaskId: 'sv-gps',
    );
    expect(dup, isFalse);
  });

  test('child can also be father of another task', () async {
    final db = AppDatabase.forTesting(openMemoryConnection());
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);

    // fleece is already child of large-bag; make fleece father of gps
    final mid = await repo.linkDependency(
      fromTaskId: 'sv-fleece',
      toTaskId: 'sv-gps',
    );
    expect(mid, isTrue);

    final blocked = await repo.blockedTaskIds();
    // gps blocked while fleece incomplete
    expect(blocked.contains('sv-gps'), isTrue);
  });

  test('reverseDependency swaps direction and positions', () async {
    final db = AppDatabase.forTesting(openMemoryConnection());
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);

    final beforeFather = (await repo.getById('sv-large-bag'))!;
    final beforeChild = (await repo.getById('sv-fleece'))!;

    final ok = await repo.reverseDependency(
      fromTaskId: 'sv-large-bag',
      toTaskId: 'sv-fleece',
    );
    expect(ok, isTrue);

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

  test('unlinkDependency removes the edge', () async {
    final db = AppDatabase.forTesting(openMemoryConnection());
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
}
