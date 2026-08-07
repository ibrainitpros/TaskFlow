import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/features/flowchart/flowchart_layout.dart';

void main() {
  final now = DateTime(2026, 8, 5);

  Task task({
    required String id,
    required String projectId,
    required String title,
    double x = 0,
    double y = 0,
  }) {
    return Task(
      id: id,
      projectId: projectId,
      title: title,
      positionX: x,
      positionY: y,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('single-project layout keeps seed coordinates', () {
    final projects = [
      Project(id: 'p1', name: 'One', createdAt: now),
    ];
    final tasks = [
      task(id: 'a', projectId: 'p1', title: 'A', x: 100, y: 40),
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
      task(id: 'a', projectId: 'p1', title: 'A', x: 10, y: 20),
      task(id: 'b', projectId: 'p2', title: 'B', x: 10, y: 20),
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

  test('multi-project phone layout stacks vertically', () {
    final projects = [
      Project(id: 'p1', name: 'One', sortOrder: 0, createdAt: now),
      Project(id: 'p2', name: 'Two', sortOrder: 1, createdAt: now),
    ];
    final tasks = [
      task(id: 'a', projectId: 'p1', title: 'A', x: 10, y: 20),
      task(id: 'b', projectId: 'p2', title: 'B', x: 10, y: 20),
    ];

    final positions = FlowchartLayout.positionsFor(
      tasks: tasks,
      projects: projects,
      stackProjectsVertically: true,
    );

    expect(positions['a'], const Offset(10, 20));
    expect(positions['b']!.dx, 10);
    // p1 bottom (20 + nodeHeight) + stack gap, then p2 keeps its local y=20.
    expect(
      positions['b']!.dy,
      20 +
          (20 + FlowchartLayout.nodeHeight + FlowchartLayout.projectStackGap),
    );
  });

  test('arrange places father above child with no overlap', () {
    final tasks = [
      task(id: 'root', projectId: 'p1', title: 'Root'),
      task(id: 'child', projectId: 'p1', title: 'Child'),
      task(id: 'sibling', projectId: 'p1', title: 'Sibling'),
    ];
    final deps = [
      const TaskDependency(id: 'd1', fromTaskId: 'root', toTaskId: 'child'),
      const TaskDependency(id: 'd2', fromTaskId: 'root', toTaskId: 'sibling'),
    ];

    final arranged = FlowchartLayout.arrange(
      tasks: tasks,
      dependencies: deps,
      viewportWidth: 390,
    );

    expect(arranged['root']!.dy, lessThan(arranged['child']!.dy));
    expect(arranged['root']!.dy, lessThan(arranged['sibling']!.dy));
    expect(arranged['child']!.dy, arranged['sibling']!.dy);

    // Siblings sit side by side without overlapping.
    final left = arranged['child']!;
    final right = arranged['sibling']!;
    final gap = (right.dx - left.dx).abs();
    expect(gap, greaterThanOrEqualTo(FlowchartLayout.nodeWidth));
  });

  test('arrange adapts denser packing on phone vs wide screens', () {
    final tasks = [
      for (var i = 0; i < 4; i++)
        task(id: 'c$i', projectId: 'p1', title: 'Child $i'),
      task(id: 'root', projectId: 'p1', title: 'Root'),
    ];
    final deps = [
      for (var i = 0; i < 4; i++)
        TaskDependency(
          id: 'd$i',
          fromTaskId: 'root',
          toTaskId: 'c$i',
        ),
    ];

    final phone = FlowchartLayout.arrange(
      tasks: tasks,
      dependencies: deps,
      viewportWidth: 360,
    );
    final desktop = FlowchartLayout.arrange(
      tasks: tasks,
      dependencies: deps,
      viewportWidth: 1200,
    );

    double span(Map<String, Offset> positions) {
      final xs = positions.values.map((o) => o.dx).toList()..sort();
      return xs.last - xs.first;
    }

    expect(span(phone), lessThanOrEqualTo(span(desktop)));
  });

  test('fitTransform keeps content readable within viewport', () {
    final matrix = FlowchartLayout.fitTransform(
      contentSize: const Size(800, 1200),
      viewportSize: const Size(390, 700),
    );
    final scale = matrix.getMaxScaleOnAxis();
    expect(scale, greaterThanOrEqualTo(0.35));
    expect(scale, lessThanOrEqualTo(1.0));
  });
}
