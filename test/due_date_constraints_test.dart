import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/due_date_constraints.dart';
import 'package:taskflow/data/models/models.dart';

Task _task(
  String id, {
  DateTime? dueAt,
  String title = '',
}) {
  final now = DateTime(2026, 1, 1);
  return Task(
    id: id,
    projectId: 'p',
    title: title.isEmpty ? id : title,
    dueAt: dueAt,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  final day1 = DateTime(2026, 8, 1, 9);
  final day2 = DateTime(2026, 8, 2, 9);
  final day3 = DateTime(2026, 8, 3, 9);
  final day4 = DateTime(2026, 8, 4, 9);

  group('ancestorIds / descendantIds', () {
    test('walks transitive chain', () {
      const deps = [
        TaskDependency(id: '1', fromTaskId: 'a', toTaskId: 'b'),
        TaskDependency(id: '2', fromTaskId: 'b', toTaskId: 'c'),
      ];
      expect(
        DueDateConstraints.ancestorIds(taskId: 'c', dependencies: deps),
        {'a', 'b'},
      );
      expect(
        DueDateConstraints.descendantIds(taskId: 'a', dependencies: deps),
        {'b', 'c'},
      );
      expect(
        DueDateConstraints.ancestorIds(taskId: 'a', dependencies: deps),
        isEmpty,
      );
      expect(
        DueDateConstraints.descendantIds(taskId: 'c', dependencies: deps),
        isEmpty,
      );
    });
  });

  group('dueDateBounds', () {
    test('direct parent sets earliest', () {
      final tasks = [
        _task('parent', dueAt: day2, title: 'Parent'),
        _task('child'),
      ];
      const deps = [
        TaskDependency(id: '1', fromTaskId: 'parent', toTaskId: 'child'),
      ];
      final bounds = DueDateConstraints.dueDateBounds(
        taskId: 'child',
        tasks: tasks,
        dependencies: deps,
      );
      expect(bounds.earliest, day2);
      expect(bounds.earliestFrom?.id, 'parent');
      expect(bounds.latest, isNull);
    });

    test('direct child sets latest', () {
      final tasks = [
        _task('parent'),
        _task('child', dueAt: day3, title: 'Child'),
      ];
      const deps = [
        TaskDependency(id: '1', fromTaskId: 'parent', toTaskId: 'child'),
      ];
      final bounds = DueDateConstraints.dueDateBounds(
        taskId: 'parent',
        tasks: tasks,
        dependencies: deps,
      );
      expect(bounds.latest, day3);
      expect(bounds.latestFrom?.id, 'child');
      expect(bounds.earliest, isNull);
    });

    test('transitive chain uses max ancestor and min descendant', () {
      final tasks = [
        _task('a', dueAt: day1),
        _task('b', dueAt: day2),
        _task('c'),
        _task('d', dueAt: day4),
        _task('e', dueAt: day3),
      ];
      // a→b→c→d, and c→e
      const deps = [
        TaskDependency(id: '1', fromTaskId: 'a', toTaskId: 'b'),
        TaskDependency(id: '2', fromTaskId: 'b', toTaskId: 'c'),
        TaskDependency(id: '3', fromTaskId: 'c', toTaskId: 'd'),
        TaskDependency(id: '4', fromTaskId: 'c', toTaskId: 'e'),
      ];
      final bounds = DueDateConstraints.dueDateBounds(
        taskId: 'c',
        tasks: tasks,
        dependencies: deps,
      );
      expect(bounds.earliest, day2); // max(a=day1, b=day2)
      expect(bounds.earliestFrom?.id, 'b');
      expect(bounds.latest, day3); // min(d=day4, e=day3)
      expect(bounds.latestFrom?.id, 'e');
    });

    test('tasks without due dates are ignored', () {
      final tasks = [
        _task('a'),
        _task('b', dueAt: day2),
        _task('c'),
      ];
      const deps = [
        TaskDependency(id: '1', fromTaskId: 'a', toTaskId: 'b'),
        TaskDependency(id: '2', fromTaskId: 'b', toTaskId: 'c'),
      ];
      final forB = DueDateConstraints.dueDateBounds(
        taskId: 'b',
        tasks: tasks,
        dependencies: deps,
      );
      expect(forB.earliest, isNull);
      expect(forB.latest, isNull);

      final forC = DueDateConstraints.dueDateBounds(
        taskId: 'c',
        tasks: tasks,
        dependencies: deps,
      );
      expect(forC.earliest, day2);
    });

    test('extraAncestorIds includes parent before edge exists', () {
      final tasks = [
        _task('parent', dueAt: day2, title: 'Parent'),
        _task('new'),
      ];
      final bounds = DueDateConstraints.dueDateBounds(
        taskId: 'new',
        tasks: tasks,
        dependencies: const [],
        extraAncestorIds: {'parent'},
      );
      expect(bounds.earliest, day2);
      expect(bounds.earliestFrom?.id, 'parent');
    });

    test('isViolatedBy and clamp', () {
      const bounds = DueDateBounds(
        earliest: null,
        latest: null,
      );
      // Reconstruct with values
      final b = DueDateBounds(
        earliest: day2,
        latest: day4,
        earliestFrom: _task('p', dueAt: day2),
        latestFrom: _task('c', dueAt: day4),
      );
      expect(b.isViolatedBy(null), isFalse);
      expect(b.isViolatedBy(day2), isFalse);
      expect(b.isViolatedBy(day3), isFalse);
      expect(b.isViolatedBy(day4), isFalse);
      expect(b.isViolatedBy(day1), isTrue);
      expect(b.clamp(day1), day2);
      expect(b.clamp(DateTime(2026, 8, 10)), day4);
      expect(bounds.hasBound, isFalse);
      expect(b.hasBound, isTrue);
    });
  });

  group('dueDatesConflictForLink', () {
    test('rejects when parent due is after child due', () {
      final tasks = [
        _task('parent', dueAt: day3),
        _task('child', dueAt: day1),
      ];
      expect(
        DueDateConstraints.dueDatesConflictForLink(
          fromId: 'parent',
          toId: 'child',
          tasks: tasks,
          dependencies: const [],
        ),
        isTrue,
      );
    });

    test('allows equal due dates', () {
      final tasks = [
        _task('parent', dueAt: day2),
        _task('child', dueAt: day2),
      ];
      expect(
        DueDateConstraints.dueDatesConflictForLink(
          fromId: 'parent',
          toId: 'child',
          tasks: tasks,
          dependencies: const [],
        ),
        isFalse,
      );
    });

    test('allows when only one side has a due date', () {
      final tasks = [
        _task('parent', dueAt: day3),
        _task('child'),
      ];
      expect(
        DueDateConstraints.dueDatesConflictForLink(
          fromId: 'parent',
          toId: 'child',
          tasks: tasks,
          dependencies: const [],
        ),
        isFalse,
      );
    });

    test('detects transitive conflict', () {
      // a(day3) → b(no date); linking b → c(day1) conflicts via a.
      final tasks = [
        _task('a', dueAt: day3),
        _task('b'),
        _task('c', dueAt: day1),
      ];
      const deps = [
        TaskDependency(id: '1', fromTaskId: 'a', toTaskId: 'b'),
      ];
      expect(
        DueDateConstraints.dueDatesConflictForLink(
          fromId: 'b',
          toId: 'c',
          tasks: tasks,
          dependencies: deps,
        ),
        isTrue,
      );
    });

    test('allows ordered transitive link', () {
      final tasks = [
        _task('a', dueAt: day1),
        _task('b'),
        _task('c', dueAt: day3),
      ];
      const deps = [
        TaskDependency(id: '1', fromTaskId: 'a', toTaskId: 'b'),
      ];
      expect(
        DueDateConstraints.dueDatesConflictForLink(
          fromId: 'b',
          toId: 'c',
          tasks: tasks,
          dependencies: deps,
        ),
        isFalse,
      );
    });
  });
}
