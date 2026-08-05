import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../data/task_filters.dart';
import '../shell/shell_state.dart';
import '../task_editor/task_editor_sheet.dart';
import 'flowchart_edges_painter.dart';
import 'flowchart_layout.dart';
import 'flowchart_node.dart';

class FlowchartView extends ConsumerStatefulWidget {
  const FlowchartView({super.key});

  @override
  ConsumerState<FlowchartView> createState() => _FlowchartViewState();
}

class _FlowchartViewState extends ConsumerState<FlowchartView> {
  String? _selectedTaskId;
  String? _draggingTaskId;
  String? _linkingFromId;
  String? _linkHoverTargetId;
  Offset? _lastGlobalPosition;
  Offset? _linkPreviewEnd;
  final Map<String, Offset> _dragOverrides = {};
  final _transformationController = TransformationController();
  final _viewerKey = GlobalKey();

  // Cached for gesture end handlers.
  List<Task> _visibleTasks = const [];
  List<Project> _projects = const [];
  Map<String, Offset> _positions = const {};

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  double get _scale =>
      _transformationController.value.getMaxScaleOnAxis().clamp(0.01, 10.0);

  bool get _interacting =>
      _draggingTaskId != null || _linkingFromId != null;

  Map<String, Offset> _worldPositions({
    required List<Task> tasks,
    required List<Project> projects,
  }) {
    final raw = FlowchartLayout.positionsFor(tasks: tasks, projects: projects);
    return {
      for (final entry in raw.entries)
        entry.key: (_dragOverrides[entry.key] ??
            entry.value.translate(
              FlowchartLayout.canvasPadding,
              FlowchartLayout.canvasPadding,
            )),
    };
  }

  Offset? _globalToScene(Offset global) {
    final box = _viewerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return null;
    final local = box.globalToLocal(global);
    return _transformationController.toScene(local);
  }

  String? _hitTestTask(Offset scenePoint, {String? excluding}) {
    for (final entry in _positions.entries) {
      if (entry.key == excluding) continue;
      final rect = Rect.fromLTWH(
        entry.value.dx,
        entry.value.dy,
        FlowchartLayout.nodeWidth,
        FlowchartLayout.nodeHeight + 18,
      );
      if (rect.contains(scenePoint)) return entry.key;
    }
    return null;
  }

  void _startMove(Task task, Offset worldTopLeft, Offset globalPosition) {
    setState(() {
      _draggingTaskId = task.id;
      _selectedTaskId = task.id;
      _lastGlobalPosition = globalPosition;
      _dragOverrides[task.id] = worldTopLeft;
    });
  }

  void _updateMove(Offset globalPosition) {
    final taskId = _draggingTaskId;
    final last = _lastGlobalPosition;
    if (taskId == null || last == null) return;

    final deltaWorld = (globalPosition - last) / _scale;
    setState(() {
      _lastGlobalPosition = globalPosition;
      final current = _dragOverrides[taskId];
      if (current != null) {
        _dragOverrides[taskId] = current + deltaWorld;
      }
    });
  }

  Future<void> _endMove(Task task) async {
    final world = _dragOverrides[task.id];
    setState(() {
      _draggingTaskId = null;
      _lastGlobalPosition = null;
    });
    if (world == null) return;

    final multi = _visibleTasks.map((t) => t.projectId).toSet().length > 1;
    final projectIndex = {
      for (var i = 0; i < _projects.length; i++) _projects[i].id: i,
    };
    final lane = multi
        ? (projectIndex[task.projectId] ?? 0) * FlowchartLayout.projectLaneWidth
        : 0.0;

    final storedX =
        (world.dx - FlowchartLayout.canvasPadding - lane).clamp(0.0, 5000.0);
    final storedY =
        (world.dy - FlowchartLayout.canvasPadding).clamp(0.0, 5000.0);

    await ref.read(taskActionsProvider).updatePosition(
          task.id,
          positionX: storedX,
          positionY: storedY,
        );

    if (mounted) {
      setState(() => _dragOverrides.remove(task.id));
    }
  }

  void _startLink(Task father, Offset globalPosition) {
    final pos = _positions[father.id];
    if (pos == null) return;
    setState(() {
      _linkingFromId = father.id;
      _selectedTaskId = father.id;
      _linkPreviewEnd = FlowchartLayout.bottomAnchor(pos);
      _linkHoverTargetId = null;
    });
    _updateLink(globalPosition);
  }

  void _updateLink(Offset globalPosition) {
    if (_linkingFromId == null) return;
    final scene = _globalToScene(globalPosition);
    if (scene == null) return;
    final hover = _hitTestTask(scene, excluding: _linkingFromId);
    setState(() {
      _linkPreviewEnd = scene;
      _linkHoverTargetId = hover;
    });
  }

  void _cancelLink() {
    if (_linkingFromId == null) return;
    setState(() {
      _linkingFromId = null;
      _linkPreviewEnd = null;
      _linkHoverTargetId = null;
    });
  }

  Future<void> _endLink(Offset globalPosition) async {
    final fromId = _linkingFromId;
    if (fromId == null) return;

    final scene = _globalToScene(globalPosition) ?? _linkPreviewEnd;
    final toId =
        scene == null ? null : _hitTestTask(scene, excluding: fromId);

    setState(() {
      _linkingFromId = null;
      _linkPreviewEnd = null;
      _linkHoverTargetId = null;
    });

    if (toId == null || !mounted) return;

    final ok = await ref.read(taskActionsProvider).linkDependency(
          fromTaskId: fromId,
          toTaskId: toId,
        );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Linked: child now depends on father'
              : 'Could not link (duplicate or would create a cycle)',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shell = ref.watch(shellProvider);
    final tasksAsync = ref.watch(tasksProvider);
    final projectsAsync = ref.watch(projectsProvider);
    final tagsAsync = ref.watch(tagsProvider);
    final depsAsync = ref.watch(dependenciesProvider);
    final blocked = ref.watch(blockedTaskIdsProvider);

    return tasksAsync.when(
      loading: () => const ColoredBox(
        color: AppColors.canvas,
        child: Center(
          child: CircularProgressIndicator(color: AppColors.accent),
        ),
      ),
      error: (error, _) => ColoredBox(
        color: AppColors.canvas,
        child: Center(
          child: Text(
            'Could not load flowchart:\n$error',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
      ),
      data: (tasks) {
        final projects = projectsAsync.valueOrNull ?? const [];
        final tags = tagsAsync.valueOrNull ?? const [];
        final deps = depsAsync.valueOrNull ?? const [];
        final projectIds = {for (final p in projects) p.id};
        final tagIds = {for (final t in tags) t.id};
        final tagsById = {for (final t in tags) t.id: t};

        final filtered = TaskFilters.forNav(
          navId: shell.selectedNavId,
          tasks: tasks,
          blockedIds: blocked,
          projectIds: projectIds,
          tagIds: tagIds,
          showCompleted: shell.showCompleted,
        );

        if (filtered.isEmpty) {
          return const ColoredBox(
            color: AppColors.canvas,
            child: Center(
              child: Text(
                'No tasks in this flowchart',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          );
        }

        final positions = _worldPositions(tasks: filtered, projects: projects);
        _visibleTasks = filtered;
        _projects = projects;
        _positions = positions;

        final rawForSize = FlowchartLayout.positionsFor(
          tasks: filtered,
          projects: projects,
        );
        var canvasSize = FlowchartLayout.canvasSize(rawForSize);
        for (final offset in positions.values) {
          canvasSize = Size(
            canvasSize.width < offset.dx + FlowchartLayout.nodeWidth + 80
                ? offset.dx + FlowchartLayout.nodeWidth + 80
                : canvasSize.width,
            canvasSize.height <
                    offset.dy + FlowchartLayout.nodeHeight + 100
                ? offset.dy + FlowchartLayout.nodeHeight + 100
                : canvasSize.height,
          );
        }

        final visibleIds = filtered.map((t) => t.id).toSet();
        final completedIds = {
          for (final t in filtered)
            if (t.isCompleted) t.id,
        };

        final linkStart = _linkingFromId == null
            ? null
            : FlowchartLayout.bottomAnchor(
                positions[_linkingFromId] ?? Offset.zero,
              );

        return ColoredBox(
          color: AppColors.canvas,
          child: Stack(
            children: [
              InteractiveViewer(
                key: _viewerKey,
                transformationController: _transformationController,
                constrained: false,
                boundaryMargin: const EdgeInsets.all(300),
                minScale: 0.35,
                maxScale: 2.5,
                panEnabled: !_interacting,
                scaleEnabled: !_interacting,
                child: SizedBox(
                  width: canvasSize.width,
                  height: canvasSize.height,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: FlowchartCanvasPainter(
                            positions: positions,
                            dependencies: deps,
                            visibleTaskIds: visibleIds,
                            completedIds: completedIds,
                            blockedIds: blocked,
                            linkPreviewStart: linkStart,
                            linkPreviewEnd: _linkPreviewEnd,
                          ),
                        ),
                      ),
                      for (final task in filtered)
                        Positioned(
                          left: positions[task.id]?.dx ?? 0,
                          top: positions[task.id]?.dy ?? 0,
                          child: FlowchartNode(
                            task: task,
                            tagsById: tagsById,
                            isBlocked: blocked.contains(task.id),
                            isSelected: _selectedTaskId == task.id,
                            isDragging: _draggingTaskId == task.id,
                            isLinkSource: _linkingFromId == task.id,
                            isLinkTargetHover: _linkHoverTargetId == task.id,
                            onTap: () {
                              if (_interacting) return;
                              setState(() => _selectedTaskId = task.id);
                              showTaskEditor(context, task: task);
                            },
                            onToggleCompleted: (value) {
                              ref
                                  .read(taskActionsProvider)
                                  .setCompleted(task.id, value);
                            },
                            onMoveStart: (global) {
                              _startMove(
                                task,
                                positions[task.id] ?? Offset.zero,
                                global,
                              );
                            },
                            onMoveUpdate: _updateMove,
                            onMoveEnd: () => _endMove(task),
                            onLinkStart: (global) => _startLink(task, global),
                            onLinkUpdate: _updateLink,
                            onLinkEnd: _endLink,
                            onLinkCancel: _cancelLink,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Material(
                  color: AppColors.background.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Text(
                      'Drag a card to move · Drag the blue + onto another card to link father → child',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
