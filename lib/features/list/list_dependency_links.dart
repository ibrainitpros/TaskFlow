import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/models.dart';

/// Layout tokens for Taskheat-style list dependency rails.
abstract final class ListDependencyStyle {
  /// Fallback / minimum estimate before measured row heights are available.
  static const double rowHeight = 64;
  static const double hubRadius = 4.5;
  static const double trackSpacing = 16;
  static const double lanePadding = 10;
  static const double cornerRadius = 7;
  static const double strokeWidth = 1.6;
  static const Color lineColor = Color(0xFF9A9AA0);

  /// Distinct link colors for the list view when multiple rails could blur together.
  static const List<Color> linkColors = [
    Color(0xFF2F6FED), // blue
    Color(0xFFE85D4C), // coral
    Color(0xFF34C759), // green
    Color(0xFFFF9500), // orange
    Color(0xFFAF52DE), // purple
    Color(0xFF00C7BE), // teal
    Color(0xFFFF2D55), // pink
    Color(0xFF5856D6), // indigo
  ];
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
  /// Set when this edge needs a distinct color from overlapping neighbors.
  Color? color;

  int get lo => math.min(fromIndex, toIndex);
  int get hi => math.max(fromIndex, toIndex);

  Color get strokeColor => color ?? ListDependencyStyle.lineColor;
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
  _assignLinkColors(edges);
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

bool _edgesConflict(ListLinkEdge a, ListLinkEdge b) {
  if (a.fromIndex == b.fromIndex ||
      a.fromIndex == b.toIndex ||
      a.toIndex == b.fromIndex ||
      a.toIndex == b.toIndex) {
    return true;
  }
  return a.lo < b.hi && b.lo < a.hi;
}

/// Colors only edges that share a hub or overlap another rail, so each
/// conflicting group stays distinguishable without recoloring isolated links.
void _assignLinkColors(List<ListLinkEdge> edges) {
  if (edges.length < 2) return;

  final needsColor = List<bool>.filled(edges.length, false);
  var anyConflict = false;
  for (var i = 0; i < edges.length; i++) {
    for (var j = i + 1; j < edges.length; j++) {
      if (!_edgesConflict(edges[i], edges[j])) continue;
      needsColor[i] = true;
      needsColor[j] = true;
      anyConflict = true;
    }
  }
  if (!anyConflict) return;

  final palette = ListDependencyStyle.linkColors;
  for (var i = 0; i < edges.length; i++) {
    if (!needsColor[i]) continue;
    final used = <Color>{};
    for (var j = 0; j < edges.length; j++) {
      if (i == j || !needsColor[j]) continue;
      final other = edges[j].color;
      if (other != null && _edgesConflict(edges[i], edges[j])) {
        used.add(other);
      }
    }
    edges[i].color = palette.firstWhere(
      (c) => !used.contains(c),
      orElse: () => palette[i % palette.length],
    );
  }
}

class ListDependencyPainter extends CustomPainter {
  ListDependencyPainter({
    required this.taskCount,
    required this.edges,
    required this.laneWidth,
    required this.hubFillColor,
    required this.rowHeights,
    Color? lineColor,
  }) : lineColor = lineColor ?? ListDependencyStyle.lineColor;

  final int taskCount;
  final List<ListLinkEdge> edges;
  final double laneWidth;
  final Color hubFillColor;
  final Color lineColor;
  final List<double> rowHeights;

  double _midY(int index) {
    var y = 0.0;
    final count = rowHeights.length;
    for (var i = 0; i < index && i < count; i++) {
      y += rowHeights[i];
    }
    final height = index < count
        ? rowHeights[index]
        : ListDependencyStyle.rowHeight;
    return y + height / 2;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final hubX = ListDependencyStyle.lanePadding + ListDependencyStyle.hubRadius;
    final stroke = Paint()
      ..strokeWidth = ListDependencyStyle.strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final hubFill = Paint()
      ..color = hubFillColor
      ..style = PaintingStyle.fill;
    final hubStroke = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    for (final edge in edges) {
      stroke.color = edge.strokeColor;
      final y0 = _midY(edge.fromIndex);
      final y1 = _midY(edge.toIndex);
      final railX = laneWidth -
          ListDependencyStyle.lanePadding -
          edge.track * ListDependencyStyle.trackSpacing;
      final path = _bracketPath(
        hubX: hubX + ListDependencyStyle.hubRadius,
        railX: railX,
        y0: y0,
        y1: y1,
      );
      canvas.drawPath(path, stroke);
      _drawArrow(canvas, hubX + ListDependencyStyle.hubRadius + 1, y1, stroke);
    }

    for (var i = 0; i < taskCount; i++) {
      final y = _midY(i);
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
    if (oldDelegate.taskCount != taskCount ||
        oldDelegate.laneWidth != laneWidth ||
        oldDelegate.hubFillColor != hubFillColor ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.edges.length != edges.length ||
        oldDelegate.rowHeights.length != rowHeights.length) {
      return true;
    }
    for (var i = 0; i < rowHeights.length; i++) {
      if (oldDelegate.rowHeights[i] != rowHeights[i]) return true;
    }
    for (var i = 0; i < edges.length; i++) {
      final a = edges[i];
      final b = oldDelegate.edges[i];
      if (a.fromIndex != b.fromIndex ||
          a.toIndex != b.toIndex ||
          a.track != b.track ||
          a.color != b.color ||
          a.dependency.id != b.dependency.id) {
        return true;
      }
    }
    return false;
  }
}
