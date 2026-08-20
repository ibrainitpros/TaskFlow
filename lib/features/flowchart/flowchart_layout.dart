import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/models.dart';

/// Layout helpers for flowchart node placement and auto-arrangement.
abstract final class FlowchartLayout {
  static const double nodeWidth = 220;
  /// Tall enough for up to 3 wrapped title lines on the card.
  static const double nodeHeight = 76;
  static const double projectLaneWidth = 680;
  static const double projectStackGap = 140;
  static const double canvasPadding = 80;
  static const double phoneBreakpoint = 700;

  /// Prefer stacking projects vertically on phone-sized viewports.
  static bool stackProjectsVertically(double viewportWidth) =>
      viewportWidth < phoneBreakpoint;

  /// World-space top-left for each visible task (without canvas padding).
  static Map<String, Offset> positionsFor({
    required List<Task> tasks,
    required List<Project> projects,
    bool stackProjectsVertically = false,
  }) {
    final indexByProject = <String, int>{
      for (var i = 0; i < projects.length; i++) projects[i].id: i,
    };
    final multiProject = tasks.map((t) => t.projectId).toSet().length > 1;

    if (!multiProject) {
      return {
        for (final task in tasks) task.id: Offset(task.positionX, task.positionY),
      };
    }

    if (stackProjectsVertically) {
      final yOffsetByProject = _verticalProjectOffsets(
        tasks: tasks,
        projects: projects,
      );
      return {
        for (final task in tasks)
          task.id: Offset(
            task.positionX,
            task.positionY + (yOffsetByProject[task.projectId] ?? 0),
          ),
      };
    }

    return {
      for (final task in tasks)
        task.id: Offset(
          task.positionX +
              (indexByProject[task.projectId] ?? 0) * projectLaneWidth,
          task.positionY,
        ),
    };
  }

  /// Cumulative Y offsets used when stacking projects on narrow screens.
  static Map<String, double> _verticalProjectOffsets({
    required List<Task> tasks,
    required List<Project> projects,
  }) {
    final tasksByProject = <String, List<Task>>{};
    for (final task in tasks) {
      tasksByProject.putIfAbsent(task.projectId, () => []).add(task);
    }

    final orderedIds = <String>[
      for (final project in projects)
        if (tasksByProject.containsKey(project.id)) project.id,
      for (final id in tasksByProject.keys)
        if (!projects.any((p) => p.id == id)) id,
    ];

    final offsets = <String, double>{};
    var cursor = 0.0;
    for (final projectId in orderedIds) {
      offsets[projectId] = cursor;
      var maxBottom = 0.0;
      for (final task in tasksByProject[projectId]!) {
        maxBottom = math.max(maxBottom, task.positionY + nodeHeight);
      }
      cursor += maxBottom + projectStackGap;
    }
    return offsets;
  }

  /// Project-relative Y offset for converting world ↔ stored coords.
  static double projectStackOffset({
    required String projectId,
    required List<Task> tasks,
    required List<Project> projects,
  }) {
    return _verticalProjectOffsets(tasks: tasks, projects: projects)[projectId] ??
        0;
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

  /// Auto-arrange visible tasks into a clean layered DAG adapted to [viewportWidth].
  ///
  /// Returns **stored** coordinates (project-relative, no canvas padding / lane).
  static Map<String, Offset> arrange({
    required List<Task> tasks,
    required List<TaskDependency> dependencies,
    required double viewportWidth,
    List<Project> projects = const [],
  }) {
    if (tasks.isEmpty) return const {};

    final hGap = _horizontalGap(viewportWidth);
    final vGap = _verticalGap(viewportWidth);

    final tasksByProject = <String, List<Task>>{};
    for (final task in tasks) {
      tasksByProject.putIfAbsent(task.projectId, () => []).add(task);
    }

    final orderedProjectIds = <String>[
      for (final project in projects)
        if (tasksByProject.containsKey(project.id)) project.id,
      for (final id in tasksByProject.keys)
        if (!projects.any((p) => p.id == id)) id,
    ];

    final result = <String, Offset>{};
    for (final projectId in orderedProjectIds) {
      final projectTasks = tasksByProject[projectId]!;
      final local = _arrangeProject(
        tasks: projectTasks,
        dependencies: dependencies,
        hGap: hGap,
        vGap: vGap,
        viewportWidth: viewportWidth,
      );
      result.addAll(local);
    }
    return result;
  }

  static double _horizontalGap(double viewportWidth) {
    if (viewportWidth < 400) return 24;
    if (viewportWidth < phoneBreakpoint) return 36;
    if (viewportWidth < 1100) return 56;
    return 72;
  }

  static double _verticalGap(double viewportWidth) {
    if (viewportWidth < phoneBreakpoint) return 96;
    return 110;
  }

  static Map<String, Offset> _arrangeProject({
    required List<Task> tasks,
    required List<TaskDependency> dependencies,
    required double hGap,
    required double vGap,
    required double viewportWidth,
  }) {
    final ids = tasks.map((t) => t.id).toSet();
    final taskById = {for (final t in tasks) t.id: t};

    final children = <String, List<String>>{
      for (final id in ids) id: <String>[],
    };
    final parents = <String, List<String>>{
      for (final id in ids) id: <String>[],
    };

    for (final dep in dependencies) {
      if (!ids.contains(dep.fromTaskId) || !ids.contains(dep.toTaskId)) {
        continue;
      }
      children[dep.fromTaskId]!.add(dep.toTaskId);
      parents[dep.toTaskId]!.add(dep.fromTaskId);
    }

    for (final list in children.values) {
      list.sort(
        (a, b) => taskById[a]!.title.toLowerCase().compareTo(
              taskById[b]!.title.toLowerCase(),
            ),
      );
    }

    final depth = <String, int>{};
    int computeDepth(String id, Set<String> visiting) {
      final cached = depth[id];
      if (cached != null) return cached;
      if (!visiting.add(id)) return 0;
      var d = 0;
      for (final parentId in parents[id]!) {
        d = math.max(d, computeDepth(parentId, visiting) + 1);
      }
      visiting.remove(id);
      return depth[id] = d;
    }

    for (final id in ids) {
      computeDepth(id, <String>{});
    }

    final layers = <int, List<String>>{};
    var maxDepth = 0;
    for (final id in ids) {
      final d = depth[id]!;
      maxDepth = math.max(maxDepth, d);
      layers.putIfAbsent(d, () => []).add(id);
    }

    for (final layer in layers.values) {
      layer.sort(
        (a, b) => taskById[a]!.title.toLowerCase().compareTo(
              taskById[b]!.title.toLowerCase(),
            ),
      );
    }

    _orderByParentBarycenter(layers: layers, parents: parents, maxDepth: maxDepth);

    final densestCount = layers.values.fold<int>(
      1,
      (best, layer) => math.max(best, layer.length),
    );
    final effectiveHGap = _fitGap(
      count: densestCount,
      preferredGap: hGap,
      viewportWidth: viewportWidth,
    );

    var maxLayerWidth = 0.0;
    for (final layer in layers.values) {
      maxLayerWidth = math.max(
        maxLayerWidth,
        _layerWidth(layer.length, effectiveHGap),
      );
    }

    final positions = <String, Offset>{};
    for (var d = 0; d <= maxDepth; d++) {
      final layer = layers[d];
      if (layer == null || layer.isEmpty) continue;
      final width = _layerWidth(layer.length, effectiveHGap);
      final startX = (maxLayerWidth - width) / 2;
      final y = d * (nodeHeight + vGap);
      for (var i = 0; i < layer.length; i++) {
        positions[layer[i]] = Offset(
          startX + i * (nodeWidth + effectiveHGap),
          y.toDouble(),
        );
      }
    }
    return positions;
  }

  static double _layerWidth(int count, double hGap) {
    if (count <= 0) return 0;
    return count * nodeWidth + (count - 1) * hGap;
  }

  /// Shrink horizontal gap so the densest layer better fits a phone screen.
  static double _fitGap({
    required int count,
    required double preferredGap,
    required double viewportWidth,
  }) {
    if (count <= 1) return preferredGap;
    final targetWidth = math.max(viewportWidth - 48, nodeWidth);
    final natural = _layerWidth(count, preferredGap);
    if (natural <= targetWidth) return preferredGap;
    final squeezed = (targetWidth - count * nodeWidth) / (count - 1);
    return math.max(16.0, squeezed);
  }

  static void _orderByParentBarycenter({
    required Map<int, List<String>> layers,
    required Map<String, List<String>> parents,
    required int maxDepth,
  }) {
    for (var pass = 0; pass < 2; pass++) {
      for (var d = 1; d <= maxDepth; d++) {
        final previous = layers[d - 1];
        final layer = layers[d];
        if (previous == null || layer == null || previous.isEmpty) continue;

        final indexOf = <String, int>{
          for (var i = 0; i < previous.length; i++) previous[i]: i,
        };

        double barycenter(String id) {
          final linked = parents[id]!.where(indexOf.containsKey).toList();
          if (linked.isEmpty) return previous.length / 2;
          var sum = 0.0;
          for (final parentId in linked) {
            sum += indexOf[parentId]!;
          }
          return sum / linked.length;
        }

        layer.sort((a, b) {
          final cmp = barycenter(a).compareTo(barycenter(b));
          if (cmp != 0) return cmp;
          return a.compareTo(b);
        });
      }
    }
  }

  /// Matrix that scales and centers [contentSize] inside [viewportSize].
  static Matrix4 fitTransform({
    required Size contentSize,
    required Size viewportSize,
    double minScale = 0.35,
    double maxScale = 1.0,
    EdgeInsets padding = const EdgeInsets.fromLTRB(16, 16, 16, 72),
  }) {
    final availW = math.max(viewportSize.width - padding.horizontal, 1.0);
    final availH = math.max(viewportSize.height - padding.vertical, 1.0);
    final contentW = math.max(contentSize.width, 1.0);
    final contentH = math.max(contentSize.height, 1.0);

    final scale = math
        .min(availW / contentW, availH / contentH)
        .clamp(minScale, maxScale);

    final dx = padding.left + (availW - contentW * scale) / 2;
    final dy = padding.top + (availH - contentH * scale) / 2;

    return Matrix4.identity()
      ..translateByDouble(dx, dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }
}
