import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/data/task_filters.dart';

void main() {
  final now = DateTime(2026, 8, 5, 15);
  final today = DateTime(2026, 8, 5, 12, 30);
  final tomorrow = DateTime(2026, 8, 6, 10);
  final nextWeek = DateTime(2026, 8, 12, 9);

  Task task({
    required String id,
    String projectId = 'p1',
    required String title,
    bool completed = false,
    DateTime? dueAt,
    String? delegate,
    List<String> tagIds = const [],
  }) {
    return Task(
      id: id,
      projectId: projectId,
      title: title,
      isCompleted: completed,
      dueAt: dueAt,
      delegate: delegate,
      tagIds: tagIds,
      createdAt: now,
      updatedAt: now,
    );
  }

  final tasks = [
    task(id: 'a', title: 'Actual focus', dueAt: tomorrow),
    task(id: 'b', title: 'Blocked child'),
    task(id: 'c', title: 'Due today', dueAt: today),
    task(id: 'd', title: 'Upcoming', dueAt: nextWeek),
    task(id: 'e', title: 'Anytime'),
    task(id: 'f', title: 'Delegated', delegate: 'Alex'),
    task(id: 'g', title: 'Done', completed: true, dueAt: today),
    task(id: 'h', title: 'Tagged', tagIds: ['tag-1'], projectId: 'p2'),
  ];

  test('actual excludes blocked, delegated, and completed', () {
    final result = TaskFilters.forNav(
      navId: 'actual',
      tasks: tasks,
      blockedIds: {'b'},
      projectIds: {'p1', 'p2'},
      tagIds: {'tag-1'},
      showCompleted: true,
      now: now,
    );
    final ids = result.map((t) => t.id).toSet();
    expect(ids.contains('a'), isTrue);
    expect(ids.contains('c'), isTrue);
    expect(ids.contains('b'), isFalse);
    expect(ids.contains('f'), isFalse);
    expect(ids.contains('g'), isFalse);
  });

  test('today includes due today', () {
    final result = TaskFilters.forNav(
      navId: 'today',
      tasks: tasks,
      blockedIds: {},
      projectIds: {'p1', 'p2'},
      tagIds: {'tag-1'},
      showCompleted: false,
      now: now,
    );
    expect(result.map((t) => t.id), ['c']);
  });

  test('tag filter and project grouping', () {
    final filtered = TaskFilters.forNav(
      navId: 'tag-1',
      tasks: tasks,
      blockedIds: {},
      projectIds: {'p1', 'p2'},
      tagIds: {'tag-1'},
      showCompleted: true,
      now: now,
    );
    expect(filtered.single.id, 'h');

    final groups = TaskFilters.groupByProject(
      tasks: filtered,
      projects: [
        Project(id: 'p1', name: 'One', createdAt: now),
        Project(id: 'p2', name: 'Two', createdAt: now),
      ],
    );
    expect(groups.single.project.id, 'p2');
    expect(groups.single.tasks.single.title, 'Tagged');
  });

  test('showCompleted false hides completed in project view', () {
    final result = TaskFilters.forNav(
      navId: 'p1',
      tasks: tasks,
      blockedIds: {},
      projectIds: {'p1', 'p2'},
      tagIds: {'tag-1'},
      showCompleted: false,
      now: now,
    );
    expect(result.any((t) => t.id == 'g'), isFalse);
  });
}
