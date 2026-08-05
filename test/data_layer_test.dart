import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/database/app_database.dart';
import 'package:taskflow/data/database/connection.dart';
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
}
