import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';

/// Layout tokens for Taskheat-style list dependency rails.
abstract final class ListDependencyStyle {
  static const double rowHeight = 52;
  static const double hubRadius = 4.5;
  static const double trackSpacing = 16;
  static const double lanePadding = 10;
  static const double cornerRadius = 7;
  static const double strokeWidth = 1.6;
  static const Color lineColor = Color(0xFF9A9AA0);
}

class ListLinkEdge {
  ListLinkEdge({
    required this.fromIndex,
    required this.toIndex,
    required this.dependency,
  });

  final int fromIndex;
  final int toIndex;
  final TaskDependency dependency;
  int track = 0;

  int get lo => math.min(fromIndex, toIndex);
  int get hi => math.max(fromIndex, toIndex);
}

/// Builds visible parent→child edges for a flat task list and assigns rail tracks.
List<ListLinkEdge> buildListLinkEdges({
  required List<Task> tasks,
  required List<TaskDependency> dependencies,
}) {
  final indexById = <String, int>{
    for (var i = 0; i < tasks.length; i++) tasks[i].id: i,
  };

  final edges = <ListLinkEdge>[];
  for (final dep in dependencies) {
    final from = indexById[dep.fromTaskId];
    final to = indexById[dep.toTaskId];
    if (from == null || to == null || from == to) continue;
    edges.add(
      ListLinkEdge(fromIndex: from, toIndex: to, dependency: dep),
    );
  }

  _assignTracks(edges);
  return edges;
}

double listLinkLaneWidth(List<ListLinkEdge> edges) {
  if (edges.isEmpty) return ListDependencyStyle.lanePadding * 2 + 18;
  var maxTrack = 0;
  for (final edge in edges) {
    maxTrack = math.max(maxTrack, edge.track);
  }
  return ListDependencyStyle.lanePadding * 2 +
      18 +
      (maxTrack + 1) * ListDependencyStyle.trackSpacing;
}

void _assignTracks(List<ListLinkEdge> edges) {
  edges.sort((a, b) {
    final span = (b.hi - b.lo).compareTo(a.hi - a.lo);
    if (span != 0) return span;
    return a.lo.compareTo(b.lo);
  });

  final trackIntervals = <List<(int lo, int hi)>>[];
  for (final edge in edges) {
    var placed = false;
    for (var t = 0; t < trackIntervals.length; t++) {
      final overlaps = trackIntervals[t].any(
        (iv) => edge.lo < iv.$2 && iv.$1 < edge.hi,
      );
      if (!overlaps) {
        edge.track = t;
        trackIntervals[t].add((edge.lo, edge.hi));
        placed = true;
        break;
      }
    }
    if (!placed) {
      edge.track = trackIntervals.length;
      trackIntervals.add([(edge.lo, edge.hi)]);
    }
  }
}

class ListDependencyPainter extends CustomPainter {
  ListDependencyPainter({
    required this.taskCount,
    required this.edges,
    required this.laneWidth,
  });

  final int taskCount;
  final List<ListLinkEdge> edges;
  final double laneWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final hubX = ListDependencyStyle.lanePadding + ListDependencyStyle.hubRadius;
    final paint = Paint()
      ..color = ListDependencyStyle.lineColor
      ..strokeWidth = ListDependencyStyle.strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final hubFill = Paint()
      ..color = AppColors.background
      ..style = PaintingStyle.fill;
    final hubStroke = Paint()
      ..color = ListDependencyStyle.lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    for (final edge in edges) {
      final y0 = (edge.fromIndex + 0.5) * ListDependencyStyle.rowHeight;
      final y1 = (edge.toIndex + 0.5) * ListDependencyStyle.rowHeight;
      final railX = laneWidth -
          ListDependencyStyle.lanePadding -
          edge.track * ListDependencyStyle.trackSpacing;
      final path = _bracketPath(
        hubX: hubX + ListDependencyStyle.hubRadius,
        railX: railX,
        y0: y0,
        y1: y1,
      );
      canvas.drawPath(path, paint);
      _drawArrow(canvas, hubX + ListDependencyStyle.hubRadius + 1, y1, paint);
    }

    for (var i = 0; i < taskCount; i++) {
      final y = (i + 0.5) * ListDependencyStyle.rowHeight;
      canvas.drawCircle(Offset(hubX, y), ListDependencyStyle.hubRadius, hubFill);
      canvas.drawCircle(Offset(hubX, y), ListDependencyStyle.hubRadius, hubStroke);
    }
  }

  Path _bracketPath({
    required double hubX,
    required double railX,
    required double y0,
    required double y1,
  }) {
    final r = ListDependencyStyle.cornerRadius;
    final goingDown = y1 >= y0;
    final dy = goingDown ? 1.0 : -1.0;
    final path = Path()..moveTo(hubX, y0);

    final firstCornerY = y0 + r * dy;
    path.lineTo(railX - r, y0);
    path.quadraticBezierTo(railX, y0, railX, firstCornerY);

    final secondCornerY = y1 - r * dy;
    path.lineTo(railX, secondCornerY);
    path.quadraticBezierTo(railX, y1, railX - r, y1);
    path.lineTo(hubX + 8, y1);
    return path;
  }

  void _drawArrow(Canvas canvas, double tipX, double y, Paint stroke) {
    const size = 5.5;
    final fill = Paint()
      ..color = stroke.color
      ..style = PaintingStyle.fill;
    final arrow = Path()
      ..moveTo(tipX, y)
      ..lineTo(tipX + size, y - size * 0.65)
      ..lineTo(tipX + size, y + size * 0.65)
      ..close();
    canvas.drawPath(arrow, fill);
  }

  @override
  bool shouldRepaint(covariant ListDependencyPainter oldDelegate) {
    return oldDelegate.taskCount != taskCount ||
        oldDelegate.laneWidth != laneWidth ||
        oldDelegate.edges != edges;
  }
}
