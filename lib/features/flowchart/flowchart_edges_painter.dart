import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';
import 'flowchart_layout.dart';

/// Shared cord geometry for painting and hit-testing dependency edges.
abstract final class FlowchartEdgeGeometry {
  static Path cordPath(Offset start, Offset end) {
    final midY = (start.dy + end.dy) / 2;
    return Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(start.dx, midY, end.dx, midY, end.dx, end.dy);
  }

  static Offset fatherAnchor(Offset cardTopLeft) =>
      FlowchartLayout.bottomAnchor(cardTopLeft);

  static Offset childAnchor(Offset cardTopLeft) =>
      FlowchartLayout.topAnchor(cardTopLeft);

  /// Nearest visible dependency within [tolerance] of [point], or null.
  static TaskDependency? hitTest({
    required Offset point,
    required Map<String, Offset> cardPositions,
    required List<TaskDependency> dependencies,
    required Set<String> visibleTaskIds,
    double tolerance = 16,
  }) {
    TaskDependency? best;
    var bestDistance = tolerance;

    for (final dep in dependencies) {
      if (!visibleTaskIds.contains(dep.fromTaskId) ||
          !visibleTaskIds.contains(dep.toTaskId)) {
        continue;
      }
      final fromPos = cardPositions[dep.fromTaskId];
      final toPos = cardPositions[dep.toTaskId];
      if (fromPos == null || toPos == null) continue;

      final path = cordPath(fatherAnchor(fromPos), childAnchor(toPos));
      final distance = _distanceToPath(point, path);
      if (distance < bestDistance) {
        bestDistance = distance;
        best = dep;
      }
    }
    return best;
  }

  static double _distanceToPath(Offset point, Path path) {
    var minDistance = double.infinity;
    for (final metric in path.computeMetrics()) {
      const samples = 28;
      for (var i = 0; i <= samples; i++) {
        final tangent = metric.getTangentForOffset(
          metric.length * (i / samples),
        );
        if (tangent == null) continue;
        final d = (tangent.position - point).distance;
        if (d < minDistance) minDistance = d;
      }
    }
    return minDistance;
  }
}

class FlowchartCanvasPainter extends CustomPainter {
  FlowchartCanvasPainter({
    required this.positions,
    required this.dependencies,
    required this.visibleTaskIds,
    required this.completedIds,
    required this.blockedIds,
    required this.gridDotColor,
    required this.edgeColor,
    required this.edgeMutedColor,
    this.selectedDependencyId,
    this.linkPreviewStart,
    this.linkPreviewEnd,
  });

  final Map<String, Offset> positions;
  final List<TaskDependency> dependencies;
  final Set<String> visibleTaskIds;
  final Set<String> completedIds;
  final Set<String> blockedIds;
  final Color gridDotColor;
  final Color edgeColor;
  final Color edgeMutedColor;
  final String? selectedDependencyId;
  final Offset? linkPreviewStart;
  final Offset? linkPreviewEnd;

  @override
  void paint(Canvas canvas, Size size) {
    _paintDotGrid(canvas, size);
    _paintEdges(canvas);
    _paintLinkPreview(canvas);
  }

  void _paintDotGrid(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = gridDotColor
      ..style = PaintingStyle.fill;

    const spacing = 24.0;
    for (double x = 0; x < size.width; x += spacing) {
      for (double y = 0; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.0, paint);
      }
    }
  }

  void _paintEdges(Canvas canvas) {
    for (final dep in dependencies) {
      if (!visibleTaskIds.contains(dep.fromTaskId) ||
          !visibleTaskIds.contains(dep.toTaskId)) {
        continue;
      }
      final fromPos = positions[dep.fromTaskId];
      final toPos = positions[dep.toTaskId];
      if (fromPos == null || toPos == null) continue;

      final start = FlowchartEdgeGeometry.fatherAnchor(fromPos);
      final end = FlowchartEdgeGeometry.childAnchor(toPos);
      final selected = dep.id == selectedDependencyId;

      final faded = completedIds.contains(dep.fromTaskId) ||
          completedIds.contains(dep.toTaskId) ||
          blockedIds.contains(dep.toTaskId);

      final color = selected
          ? AppColors.tagOrange
          : faded
              ? edgeMutedColor
              : edgeColor;

      _drawCord(
        canvas,
        start,
        end,
        color,
        strokeWidth: selected ? 4 : 2.75,
      );
    }
  }

  void _paintLinkPreview(Canvas canvas) {
    final start = linkPreviewStart;
    final end = linkPreviewEnd;
    if (start == null || end == null) return;
    _drawCord(
      canvas,
      start,
      end,
      AppColors.tagOrange,
      strokeWidth: 3,
      dashed: true,
    );
  }

  void _drawCord(
    Canvas canvas,
    Offset start,
    Offset end,
    Color color, {
    double strokeWidth = 2,
    bool dashed = false,
  }) {
    final stroke = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = FlowchartEdgeGeometry.cordPath(start, end);

    if (dashed) {
      final metrics = path.computeMetrics().toList();
      for (final metric in metrics) {
        const dash = 8.0;
        const gap = 5.0;
        var distance = 0.0;
        while (distance < metric.length) {
          final next = math.min(distance + dash, metric.length);
          canvas.drawPath(metric.extractPath(distance, next), stroke);
          distance = next + gap;
        }
      }
    } else {
      canvas.drawPath(path, stroke);
    }

    final midY = (start.dy + end.dy) / 2;
    final before = Offset(end.dx, midY);
    final angle = math.atan2(end.dy - before.dy, end.dx - before.dx);
    const size = 10.0;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final arrow = Path()
      ..moveTo(end.dx, end.dy)
      ..lineTo(
        end.dx - size * math.cos(angle - 0.4),
        end.dy - size * math.sin(angle - 0.4),
      )
      ..lineTo(
        end.dx - size * math.cos(angle + 0.4),
        end.dy - size * math.sin(angle + 0.4),
      )
      ..close();
    canvas.drawPath(arrow, fill);

    canvas.drawCircle(
      start,
      4,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant FlowchartCanvasPainter oldDelegate) {
    return oldDelegate.positions != positions ||
        oldDelegate.dependencies != dependencies ||
        oldDelegate.visibleTaskIds != visibleTaskIds ||
        oldDelegate.completedIds != completedIds ||
        oldDelegate.blockedIds != blockedIds ||
        oldDelegate.gridDotColor != gridDotColor ||
        oldDelegate.edgeColor != edgeColor ||
        oldDelegate.edgeMutedColor != edgeMutedColor ||
        oldDelegate.selectedDependencyId != selectedDependencyId ||
        oldDelegate.linkPreviewStart != linkPreviewStart ||
        oldDelegate.linkPreviewEnd != linkPreviewEnd;
  }
}
