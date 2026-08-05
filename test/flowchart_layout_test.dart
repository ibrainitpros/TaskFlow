import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/features/flowchart/flowchart_layout.dart';

void main() {
  final now = DateTime(2026, 8, 5);

  test('single-project layout keeps seed coordinates', () {
    final projects = [
      Project(id: 'p1', name: 'One', createdAt: now),
    ];
    final tasks = [
      Task(
        id: 'a',
        projectId: 'p1',
        title: 'A',
        positionX: 100,
        positionY: 40,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final positions = FlowchartLayout.positionsFor(
      tasks: tasks,
      projects: projects,
    );
    expect(positions['a'], const Offset(100, 40));
  });

  test('multi-project layout offsets lanes', () {
    final projects = [
      Project(id: 'p1', name: 'One', sortOrder: 0, createdAt: now),
      Project(id: 'p2', name: 'Two', sortOrder: 1, createdAt: now),
    ];
    final tasks = [
      Task(
        id: 'a',
        projectId: 'p1',
        title: 'A',
        positionX: 10,
        positionY: 20,
        createdAt: now,
        updatedAt: now,
      ),
      Task(
        id: 'b',
        projectId: 'p2',
        title: 'B',
        positionX: 10,
        positionY: 20,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final positions = FlowchartLayout.positionsFor(
      tasks: tasks,
      projects: projects,
    );
    expect(positions['a'], const Offset(10, 20));
    expect(
      positions['b']!.dx,
      10 + FlowchartLayout.projectLaneWidth,
    );
  });
}
