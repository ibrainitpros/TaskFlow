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

  test('sortParentsFirst puts prerequisites above children', () {
    final linked = [
      task(id: 'child', title: 'Make sandwich'),
      task(id: 'bread', title: 'Get bread'),
      task(id: 'cheese', title: 'Get cheese'),
      task(id: 'jam', title: 'Get jam'),
    ];
    const deps = [
      TaskDependency(id: 'd1', fromTaskId: 'bread', toTaskId: 'child'),
      TaskDependency(id: 'd2', fromTaskId: 'cheese', toTaskId: 'child'),
      TaskDependency(id: 'd3', fromTaskId: 'jam', toTaskId: 'child'),
    ];

    final ordered = TaskFilters.sortParentsFirst(
      tasks: linked,
      dependencies: deps,
      blockedIds: {'child'},
    );
    final ids = ordered.map((t) => t.id).toList();

    expect(ids.last, 'child');
    expect(ids.indexOf('bread'), lessThan(ids.indexOf('child')));
    expect(ids.indexOf('cheese'), lessThan(ids.indexOf('child')));
    expect(ids.indexOf('jam'), lessThan(ids.indexOf('child')));
  });

  test('Actual (unblocked) tasks stay above blocked children', () {
    final linked = [
      task(id: 'mid', title: 'Mid blocked child'),
      task(id: 'root', title: 'Actual parent'),
      task(id: 'leaf', title: 'Deep blocked child'),
      task(id: 'other', title: 'Another actual'),
    ];
    const deps = [
      TaskDependency(id: 'd1', fromTaskId: 'root', toTaskId: 'mid'),
      TaskDependency(id: 'd2', fromTaskId: 'mid', toTaskId: 'leaf'),
    ];

    final ordered = TaskFilters.sortParentsFirst(
      tasks: linked,
      dependencies: deps,
      blockedIds: {'mid', 'leaf'},
    );
    final ids = ordered.map((t) => t.id).toList();

    expect(ids.take(2).toSet(), {'root', 'other'});
    expect(ids.indexOf('root'), lessThan(ids.indexOf('mid')));
    expect(ids.indexOf('mid'), lessThan(ids.indexOf('leaf')));
    expect(ids.indexOf('other'), lessThan(ids.indexOf('mid')));
  });

  test('groupByProject orders parents before children within a project', () {
    final grouped = TaskFilters.groupByProject(
      tasks: [
        task(id: 'child', title: 'Child'),
        task(id: 'parent', title: 'Parent'),
      ],
      projects: [
        Project(id: 'p1', name: 'One', createdAt: now),
      ],
      dependencies: const [
        TaskDependency(id: 'd1', fromTaskId: 'parent', toTaskId: 'child'),
      ],
      blockedIds: {'child'},
    );

    expect(grouped.single.tasks.map((t) => t.id), ['parent', 'child']);
  });
}
