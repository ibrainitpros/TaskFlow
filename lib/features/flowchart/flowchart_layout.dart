import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/models.dart';

/// Layout helpers for flowchart node placement.
abstract final class FlowchartLayout {
  static const double nodeWidth = 220;
  static const double nodeHeight = 58;
  static const double projectLaneWidth = 680;
  static const double canvasPadding = 80;

  /// World-space top-left for each visible task.
  static Map<String, Offset> positionsFor({
    required List<Task> tasks,
    required List<Project> projects,
  }) {
    final indexByProject = <String, int>{
      for (var i = 0; i < projects.length; i++) projects[i].id: i,
    };
    final multiProject = tasks.map((t) => t.projectId).toSet().length > 1;

    return {
      for (final task in tasks)
        task.id: Offset(
          task.positionX +
              (multiProject
                  ? (indexByProject[task.projectId] ?? 0) * projectLaneWidth
                  : 0),
          task.positionY,
        ),
    };
  }

  static Size canvasSize(Map<String, Offset> positions) {
    if (positions.isEmpty) {
      return const Size(800, 600);
    }
    var maxX = 0.0;
    var maxY = 0.0;
    for (final offset in positions.values) {
      maxX = math.max(maxX, offset.dx + nodeWidth);
      maxY = math.max(maxY, offset.dy + nodeHeight);
    }
    return Size(
      maxX + canvasPadding * 2,
      maxY + canvasPadding * 2,
    );
  }

  static Offset nodeCenter(Offset topLeft) => Offset(
        topLeft.dx + nodeWidth / 2,
        topLeft.dy + nodeHeight / 2,
      );

  static Offset bottomAnchor(Offset topLeft) => Offset(
        topLeft.dx + nodeWidth / 2,
        topLeft.dy + nodeHeight,
      );

  static Offset topAnchor(Offset topLeft) => Offset(
        topLeft.dx + nodeWidth / 2,
        topLeft.dy,
      );
}
