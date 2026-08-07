import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/database/app_database.dart';
import 'package:taskflow/data/database/connection.dart';
import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/data/repositories/project_repository.dart';
import 'package:taskflow/data/repositories/tag_repository.dart';
import 'package:taskflow/data/repositories/task_repository.dart';
import 'package:taskflow/data/seed/seed_data.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting(openMemoryConnection());
    await SeedData(db).seed();
  });

  tearDown(() async {
    await db.close();
  });

  test('seed creates three projects and tags', () async {
    final projects = await ProjectRepository(db).getAll();
    final tags = await TagRepository(db).getAll();

    expect(projects.map((p) => p.id), [
      SeedIds.summerVacation,
      SeedIds.promoMovie,
      SeedIds.houseParty,
    ]);
    expect(tags.length, greaterThanOrEqualTo(3));
    expect(tags.map((t) => t.id), contains(SeedIds.thingsToBuy));
  });

  test('seed creates tasks with dependencies', () async {
    final tasks = await TaskRepository(db).getAll();
    final deps = await TaskRepository(db).getDependencies();

    expect(tasks, isNotEmpty);
    expect(deps, isNotEmpty);
    expect(tasks.any((t) => t.title == 'Travel adapter'), isTrue);
    expect(tasks.any((t) => t.isCompleted), isTrue);
    expect(tasks.any((t) => t.isDelegated), isTrue);
  });

  test('nav counts reflect seed data', () async {
    final counts = await TaskRepository(db).computeNavCounts();

    expect(counts.byProject[SeedIds.summerVacation], greaterThan(0));
    expect(counts.byProject[SeedIds.promoMovie], greaterThan(0));
    expect(counts.completed, greaterThan(0));
    expect(counts.delegated, greaterThan(0));
    expect(counts.actual, greaterThan(0));
    expect(counts.byTag[SeedIds.thingsToBuy], greaterThan(0));
  });

  test('ensureSeeded is a no-op when data exists', () async {
    final before = await ProjectRepository(db).getAll();
    await SeedData(db).ensureSeeded();
    final after = await ProjectRepository(db).getAll();
    expect(after.length, before.length);
  });

  test('tag create update and delete cascade across tasks', () async {
    final tags = TagRepository(db);
    final tasks = TaskRepository(db);

    final created = await tags.createTag(
      name: 'Urgent',
      colorValue: 0xFFFF3B30,
    );
    expect(created.name, 'Urgent');

    final allTasks = await tasks.getAll();
    final target = allTasks.first;
    await tasks.upsert(
      target.copyWith(tagIds: [...target.tagIds, created.id]),
    );

    await tags.upsert(
      Tag(
        id: created.id,
        name: 'Very urgent',
        colorValue: 0xFFAF52DE,
        sortOrder: created.sortOrder,
      ),
    );
    final renamed = await tags.getById(created.id);
    expect(renamed?.name, 'Very urgent');
    expect(renamed?.colorValue, 0xFFAF52DE);

    final withTag = await tasks.getById(target.id);
    expect(withTag?.tagIds, contains(created.id));

    await tags.deleteTag(created.id);
    expect(await tags.getById(created.id), isNull);
    final afterDelete = await tasks.getById(target.id);
    expect(afterDelete?.tagIds, isNot(contains(created.id)));
  });

  test('watchAll emits task tags immediately after upsert', () async {
    final tags = TagRepository(db);
    final tasks = TaskRepository(db);
    final tag = await tags.createTag(
      name: 'Immediate',
      colorValue: 0xFF007AFF,
    );
    final target = (await tasks.getAll()).first;

    // Subscribe before writing so we observe the post-upsert emission.
    final seen = <List<String>>[];
    final sub = tasks.watchAll().listen((list) {
      seen.add(list.firstWhere((t) => t.id == target.id).tagIds);
    });
    addTearDown(sub.cancel);

    // Allow the initial emission to arrive.
    await Future<void>.delayed(Duration.zero);
    await pumpEventQueue();

    await tasks.upsert(
      target.copyWith(tagIds: [...target.tagIds, tag.id]),
    );
    await pumpEventQueue();

    expect(
      seen.any((ids) => ids.contains(tag.id)),
      isTrue,
      reason: 'Tagged task should appear in watchAll right after upsert',
    );
  });
}
