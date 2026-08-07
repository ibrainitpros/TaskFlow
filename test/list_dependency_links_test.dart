import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/features/list/list_dependency_links.dart';

Task _task(String id) => Task(
      id: id,
      projectId: 'p',
      title: id,
      createdAt: DateTime(2024),
      updatedAt: DateTime(2024),
    );

void main() {
  test('buildListLinkEdges assigns nested tracks for overlapping spans', () {
    final tasks = [
      _task('a'),
      _task('b'),
      _task('c'),
      _task('d'),
    ];
    const deps = [
      TaskDependency(id: '1', fromTaskId: 'a', toTaskId: 'd'),
      TaskDependency(id: '2', fromTaskId: 'a', toTaskId: 'c'),
      TaskDependency(id: '3', fromTaskId: 'b', toTaskId: 'd'),
    ];

    final edges = buildListLinkEdges(tasks: tasks, dependencies: deps);
    expect(edges.length, 3);

    final byPair = {
      for (final e in edges) '${e.fromIndex}->${e.toIndex}': e.track,
    };
    // Longest span and overlapping spans must not share a track.
    expect(byPair['0->3'] != byPair['0->2'], isTrue);
    expect(byPair['0->3'] != byPair['1->3'], isTrue);

    final width = listLinkLaneWidth(edges);
    expect(width, greaterThan(ListDependencyStyle.lanePadding * 2));
  });

  test('ignores dependencies whose endpoints are outside the list', () {
    final edges = buildListLinkEdges(
      tasks: [_task('a'), _task('b')],
      dependencies: const [
        TaskDependency(id: '1', fromTaskId: 'a', toTaskId: 'z'),
      ],
    );
    expect(edges, isEmpty);
  });
}
