import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/magic/magic_breakdown_runner.dart';
import '../../core/magic/magic_generating_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../data/completion_messages.dart';
import '../../data/due_date_constraints.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../data/task_filters.dart';
import '../auth/auth_providers.dart';
import '../shell/link_sub_project_dialog.dart';
import '../shell/shell_state.dart';
import '../task_editor/task_editor_sheet.dart';
import 'flowchart_edges_painter.dart';
import 'flowchart_layout.dart';
import 'flowchart_node.dart';

enum _LinkMode { none, child, prerequisite }

enum _EdgeAction { reverse, insertBetween, delete }

String _linkResultMessage(LinkResult result) {
  return switch (result) {
    LinkResult.ok => 'Linked parent → child',
    LinkResult.dueDateConflict => 'Could not link (due dates conflict)',
    LinkResult.duplicateOrCycle =>
      'Could not link (duplicate or would create a cycle)',
  };
}

class FlowchartView extends ConsumerStatefulWidget {
  const FlowchartView({super.key});

  @override
  ConsumerState<FlowchartView> createState() => _FlowchartViewState();
}

class _FlowchartViewState extends ConsumerState<FlowchartView> {
  String? _selectedTaskId;
  String? _selectedDependencyId;
  String? _draggingTaskId;
  _LinkMode _linkMode = _LinkMode.none;
  String? _linkingFromId;
  String? _linkHoverTargetId;
  Offset? _lastGlobalPosition;
  Offset? _linkPreviewEnd;
  /// True while a port is pressed, before drag slop — disables canvas pan.
  bool _linkArmed = false;
  final Map<String, Offset> _dragOverrides = {};
  final _transformationController = TransformationController();
  final _viewerKey = GlobalKey();
  bool _arranging = false;
  int? _handledFocusToken;

  // Cached for gesture end handlers.
  List<Task> _visibleTasks = const [];
  List<Project> _projects = const [];
  List<TaskDependency> _dependencies = const [];
  Map<String, Offset> _positions = const {};
  bool _stackProjects = false;

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  double get _scale =>
      _transformationController.value.getMaxScaleOnAxis().clamp(0.01, 10.0);

  bool get _interacting =>
      _draggingTaskId != null ||
      _linkMode != _LinkMode.none ||
      _linkArmed ||
      _arranging;

  Map<String, int> _fatherCounts(List<TaskDependency> deps) {
    final counts = <String, int>{};
    for (final dep in deps) {
      counts.update(dep.toTaskId, (value) => value + 1, ifAbsent: () => 1);
    }
    return counts;
  }

  Map<String, int> _childCounts(List<TaskDependency> deps) {
    final counts = <String, int>{};
    for (final dep in deps) {
      counts.update(dep.fromTaskId, (value) => value + 1, ifAbsent: () => 1);
    }
    return counts;
  }

  Map<String, Offset> _worldPositions({
    required List<Task> tasks,
    required List<Project> projects,
    required bool stackProjects,
  }) {
    final raw = FlowchartLayout.positionsFor(
      tasks: tasks,
      projects: projects,
      stackProjectsVertically: stackProjects,
    );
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
        FlowchartLayout.nodeHeight + (FlowchartNode.portInset * 2),
      );
      if (rect.contains(scenePoint)) return entry.key;
    }
    return null;
  }

  Map<String, Offset> _cardPositionsForEdges(Map<String, Offset> world) {
    return {
      for (final entry in world.entries)
        entry.key: entry.value.translate(0, FlowchartNode.portInset),
    };
  }

  void _focusTaskIfNeeded(Map<String, Offset> positions) {
    final shell = ref.read(shellProvider);
    final taskId = shell.focusedTaskId;
    if (taskId == null) return;
    if (_handledFocusToken == shell.focusToken) return;
    if (positions[taskId] == null) return;

    _handledFocusToken = shell.focusToken;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _selectedTaskId = taskId;
        _selectedDependencyId = null;
      });
      _panToTask(taskId, positions);
      ref.read(shellProvider.notifier).clearFocusedTask();
    });
  }

  void _panToTask(String taskId, Map<String, Offset> positions) {
    final pos = positions[taskId];
    final box = _viewerKey.currentContext?.findRenderObject() as RenderBox?;
    if (pos == null || box == null || !box.hasSize) {
      // Viewer may not be laid out yet on the first frame after switching views.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final retryPos = _positions[taskId];
        final retryBox =
            _viewerKey.currentContext?.findRenderObject() as RenderBox?;
        if (retryPos == null || retryBox == null || !retryBox.hasSize) return;
        _applyPan(retryPos, retryBox.size);
      });
      return;
    }
    _applyPan(pos, box.size);
  }

  void _applyPan(Offset pos, Size viewport) {
    final center = FlowchartLayout.nodeCenter(
      pos.translate(0, FlowchartNode.portInset),
    );
    const scale = 1.0;
    _transformationController.value = Matrix4.identity()
      ..translateByDouble(
        viewport.width / 2 - center.dx * scale,
        viewport.height / 2 - center.dy * scale,
        0,
        1,
      )
      ..scaleByDouble(scale, scale, 1, 1);
  }

  Future<void> _onCanvasTap(Offset canvasLocal) async {
    if (_interacting) return;

    // Prefer task cards over edges when both are near the tap.
    if (_hitTestTask(canvasLocal) != null) return;

    final hit = FlowchartEdgeGeometry.hitTest(
      point: canvasLocal,
      cardPositions: _cardPositionsForEdges(_positions),
      dependencies: _dependencies,
      visibleTaskIds: _visibleTasks.map((t) => t.id).toSet(),
    );

    if (hit == null) {
      if (_selectedDependencyId != null) {
        setState(() => _selectedDependencyId = null);
      }
      return;
    }

    setState(() {
      _selectedDependencyId = hit.id;
      _selectedTaskId = null;
    });
    await _showEdgeActions(hit);
  }

  Future<void> _showEdgeActions(TaskDependency dependency) async {
    final action = await showModalBottomSheet<_EdgeAction>(
      context: context,
      backgroundColor: context.colors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        final colors = context.colors;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.divider,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.swap_vert_rounded),
                title: const Text('Change direction'),
                subtitle: const Text('Parent becomes child and positions swap'),
                onTap: () => Navigator.pop(context, _EdgeAction.reverse),
              ),
              ListTile(
                leading: const Icon(Icons.add_box_outlined),
                title: const Text('Insert task between'),
                subtitle: const Text(
                  'New task becomes child of parent and parent of child',
                ),
                onTap: () => Navigator.pop(context, _EdgeAction.insertBetween),
              ),
              ListTile(
                leading: const Icon(Icons.link_off_rounded, color: Colors.redAccent),
                title: const Text('Delete link'),
                subtitle: const Text('Remove this parent → child connection'),
                onTap: () => Navigator.pop(context, _EdgeAction.delete),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );

    if (!mounted) return;
    setState(() => _selectedDependencyId = null);

    if (action == null) return;
    switch (action) {
      case _EdgeAction.reverse:
        await _reverseEdge(dependency);
      case _EdgeAction.insertBetween:
        await _insertBetweenEdge(dependency);
      case _EdgeAction.delete:
        await _deleteEdge(dependency);
    }
  }

  Future<void> _reverseEdge(TaskDependency dependency) async {
    final fatherWorld = _positions[dependency.fromTaskId];
    final childWorld = _positions[dependency.toTaskId];

    final result = await ref.read(taskActionsProvider).reverseDependency(
          fromTaskId: dependency.fromTaskId,
          toTaskId: dependency.toTaskId,
        );
    if (!mounted) return;

    if (result != LinkResult.ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result == LinkResult.dueDateConflict
                ? 'Could not reverse (due dates conflict)'
                : 'Could not reverse (would create a cycle)',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    if (fatherWorld != null && childWorld != null) {
      setState(() {
        _dragOverrides[dependency.fromTaskId] = childWorld;
        _dragOverrides[dependency.toTaskId] = fatherWorld;
      });
      // Drop optimistic overrides once streams refresh positions.
      Future<void>.delayed(const Duration(milliseconds: 80), () {
        if (!mounted) return;
        setState(() {
          _dragOverrides.remove(dependency.fromTaskId);
          _dragOverrides.remove(dependency.toTaskId);
        });
      });
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Direction reversed · positions swapped'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _deleteEdge(TaskDependency dependency) async {
    await ref.read(taskActionsProvider).unlinkDependency(
          fromTaskId: dependency.fromTaskId,
          toTaskId: dependency.toTaskId,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Link deleted'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _insertBetweenEdge(TaskDependency dependency) async {
    final mid = await ref.read(taskActionsProvider).insertTaskBetween(
          fromTaskId: dependency.fromTaskId,
          toTaskId: dependency.toTaskId,
        );
    if (!mounted) return;

    if (mid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not insert task on this link'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    setState(() => _selectedTaskId = mid.id);
    await _autoArrange(extraTask: mid);
    if (!mounted) return;
    await showTaskEditor(context, task: mid);
  }

  void _startMove(Task task, Offset worldTopLeft, Offset globalPosition) {
    setState(() {
      _draggingTaskId = task.id;
      _selectedTaskId = task.id;
      _lastGlobalPosition = globalPosition;
      _dragOverrides[task.id] = worldTopLeft;
      _linkHoverTargetId = null;
    });
  }

  void _updateMove(Offset globalPosition) {
    final taskId = _draggingTaskId;
    final last = _lastGlobalPosition;
    if (taskId == null || last == null) return;

    final deltaWorld = (globalPosition - last) / _scale;
    final scene = _globalToScene(globalPosition);
    // Dropping this card onto another joins them: dragged card = parent.
    final hover =
        scene == null ? null : _hitTestTask(scene, excluding: taskId);
    setState(() {
      _lastGlobalPosition = globalPosition;
      final current = _dragOverrides[taskId];
      if (current != null) {
        _dragOverrides[taskId] = current + deltaWorld;
      }
      _linkHoverTargetId = hover;
    });
  }

  Future<void> _endMove(Task task) async {
    final world = _dragOverrides[task.id];
    final joinTargetId = _linkHoverTargetId;
    setState(() {
      _draggingTaskId = null;
      _lastGlobalPosition = null;
      _linkHoverTargetId = null;
    });
    if (world == null) return;

    final multi = _visibleTasks.map((t) => t.projectId).toSet().length > 1;
    final projectIndex = {
      for (var i = 0; i < _projects.length; i++) _projects[i].id: i,
    };

    var laneX = 0.0;
    var stackY = 0.0;
    if (multi) {
      if (_stackProjects) {
        stackY = FlowchartLayout.projectStackOffset(
          projectId: task.projectId,
          tasks: _visibleTasks,
          projects: _projects,
        );
      } else {
        laneX =
            (projectIndex[task.projectId] ?? 0) * FlowchartLayout.projectLaneWidth;
      }
    }

    final storedX =
        (world.dx - FlowchartLayout.canvasPadding - laneX).clamp(0.0, 5000.0);
    final storedY =
        (world.dy - FlowchartLayout.canvasPadding - stackY).clamp(0.0, 5000.0);

    await ref.read(taskActionsProvider).updatePosition(
          task.id,
          positionX: storedX,
          positionY: storedY,
        );

    if (mounted) {
      setState(() => _dragOverrides.remove(task.id));
    }

    if (joinTargetId == null || !mounted) return;

    final result = await ref.read(taskActionsProvider).linkDependency(
          fromTaskId: task.id,
          toTaskId: joinTargetId,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_linkResultMessage(result)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _armLink() {
    if (_linkArmed) return;
    setState(() => _linkArmed = true);
  }

  void _startLink(Task task, _LinkMode mode, Offset globalPosition) {
    final pos = _positions[task.id];
    if (pos == null) return;
    final anchor = mode == _LinkMode.child
        ? FlowchartLayout.bottomAnchor(
            pos.translate(0, FlowchartNode.portInset),
          )
        : FlowchartLayout.topAnchor(
            pos.translate(0, FlowchartNode.portInset),
          );
    setState(() {
      _linkArmed = false;
      _linkMode = mode;
      _linkingFromId = task.id;
      _selectedTaskId = task.id;
      _linkPreviewEnd = anchor;
      _linkHoverTargetId = null;
    });
    _updateLink(globalPosition);
  }

  void _updateLink(Offset globalPosition) {
    if (_linkMode == _LinkMode.none) return;
    final scene = _globalToScene(globalPosition);
    if (scene == null) return;
    final hover = _hitTestTask(scene, excluding: _linkingFromId);
    setState(() {
      _linkPreviewEnd = scene;
      _linkHoverTargetId = hover;
    });
  }

  void _cancelLink() {
    if (_linkMode == _LinkMode.none && !_linkArmed) return;
    setState(() {
      _linkArmed = false;
      _linkMode = _LinkMode.none;
      _linkingFromId = null;
      _linkPreviewEnd = null;
      _linkHoverTargetId = null;
    });
  }

  Future<void> _endLink(Offset globalPosition) async {
    final fromId = _linkingFromId;
    final mode = _linkMode;
    if (fromId == null || mode == _LinkMode.none) {
      _cancelLink();
      return;
    }

    final scene = _globalToScene(globalPosition) ?? _linkPreviewEnd;
    final targetId =
        scene == null ? null : _hitTestTask(scene, excluding: fromId);

    setState(() {
      _linkArmed = false;
      _linkMode = _LinkMode.none;
      _linkingFromId = null;
      _linkPreviewEnd = null;
      _linkHoverTargetId = null;
    });

    if (targetId == null || !mounted) return;

    // Child port: start = parent. Prerequisite port: target = parent.
    final fatherId = mode == _LinkMode.child ? fromId : targetId;
    final childId = mode == _LinkMode.child ? targetId : fromId;

    final result = await ref.read(taskActionsProvider).linkDependency(
          fromTaskId: fatherId,
          toTaskId: childId,
        );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_linkResultMessage(result)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _createPrerequisite(Task child) async {
    final father = await ref.read(taskActionsProvider).createPrerequisiteTask(
          child: child,
        );
    if (!mounted) return;
    setState(() => _selectedTaskId = father.id);
    await _autoArrange(extraTask: father);
    if (!mounted) return;
    await showTaskEditor(context, task: father);
  }

  Future<void> _createChild(Task parent) async {
    final child = await ref.read(taskActionsProvider).createDependentTask(
          parent: parent,
        );
    if (!mounted) return;
    setState(() => _selectedTaskId = child.id);
    await _autoArrange(extraTask: child);
    if (!mounted) return;
    await showTaskEditor(context, task: child);
  }

  Future<void> _toggleCompleted(Task task, bool value) async {
    final gateTaskIds = ref.read(gateTaskIdsProvider);
    final ok = await ref.read(taskActionsProvider).setCompleted(task.id, value);
    if (!mounted || ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          completionBlockedMessage(
            task: task,
            currentUserId: ref.read(authUserProvider)?.id,
            gateTaskIds: gateTaskIds,
          ),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _linkSubProject(Task task) async {
    final subProjects = ref.read(subProjectByGateTaskProvider);
    if (subProjects.containsKey(task.id)) {
      await showTaskEditor(context, task: task);
      return;
    }
    await showLinkSubProjectDialog(
      context,
      mode: SubProjectDialogMode.create,
      parentProjectId: task.projectId,
      linkedTaskId: task.id,
      defaultName: task.title.trim().isEmpty ? 'Sub-project' : task.title.trim(),
    );
  }

  Future<void> _autoArrange({Task? extraTask}) async {
    if (_arranging) return;

    final tasks = [
      for (final task in _visibleTasks)
        if (task.id != extraTask?.id) task,
      ?extraTask,
    ];
    if (tasks.isEmpty) return;

    final deps = extraTask == null
        ? _dependencies
        : await ref.read(taskRepositoryProvider).getDependencies();
    if (!mounted) return;

    final viewport = MediaQuery.sizeOf(context);
    final stackProjects =
        FlowchartLayout.stackProjectsVertically(viewport.width);
    final arranged = FlowchartLayout.arrange(
      tasks: tasks,
      dependencies: deps,
      viewportWidth: viewport.width,
      projects: _projects,
    );

    final optimisticTasks = [
      for (final task in tasks)
        task.copyWith(
          positionX: arranged[task.id]?.dx ?? task.positionX,
          positionY: arranged[task.id]?.dy ?? task.positionY,
        ),
    ];
    final previewWorld = _worldPositions(
      tasks: optimisticTasks,
      projects: _projects,
      stackProjects: stackProjects,
    );
    final contentSize = FlowchartLayout.canvasSize(
      FlowchartLayout.positionsFor(
        tasks: optimisticTasks,
        projects: _projects,
        stackProjectsVertically: stackProjects,
      ),
    );

    setState(() {
      _arranging = true;
      _visibleTasks = optimisticTasks;
      _dependencies = deps;
      _dragOverrides
        ..clear()
        ..addAll(previewWorld);
    });

    _transformationController.value = FlowchartLayout.fitTransform(
      contentSize: contentSize,
      viewportSize: viewport,
    );

    await ref.read(taskActionsProvider).updatePositions({
      for (final entry in arranged.entries)
        entry.key: (positionX: entry.value.dx, positionY: entry.value.dy),
    });

    if (!mounted) return;
    setState(() {
      _arranging = false;
      _dragOverrides.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final shell = ref.watch(shellProvider);
    final tasksAsync = ref.watch(uiTasksProvider);
    final projectsAsync = ref.watch(uiProjectsProvider);
    final tagsAsync = ref.watch(tagsProvider);
    final depsAsync = ref.watch(dependenciesProvider);
    final blocked = ref.watch(blockedTaskIdsProvider);
    final gateTaskIds = ref.watch(gateTaskIdsProvider);
    final magicGenerating = ref.watch(magicGeneratingIdsProvider);
    final templateProjectIds = ref.watch(templateProjectIdsProvider);
    final completionEnabled = !ref.watch(isTemplateContextProvider);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final stackProjects = FlowchartLayout.stackProjectsVertically(viewportWidth);

    final colors = context.colors;

    return tasksAsync.when(
      loading: () => ColoredBox(
        color: colors.canvas,
        child: const Center(
          child: CircularProgressIndicator(color: AppColors.accent),
        ),
      ),
      error: (error, _) => ColoredBox(
        color: colors.canvas,
        child: Center(
          child: Text(
            'Could not load flowchart:\n$error',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.textSecondary),
          ),
        ),
      ),
      data: (tasks) {
        final projects = projectsAsync.value ?? const [];
        final tags = tagsAsync.value ?? const [];
        final deps = depsAsync.value ?? const [];
        final fatherCounts = _fatherCounts(deps);
        final childCounts = _childCounts(deps);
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
          templateProjectIds: templateProjectIds,
        );

        if (filtered.isEmpty) {
          return ColoredBox(
            color: colors.canvas,
            child: Center(
              child: Text(
                'No tasks in this flowchart',
                style: TextStyle(color: colors.textSecondary),
              ),
            ),
          );
        }

        final positions = _worldPositions(
          tasks: filtered,
          projects: projects,
          stackProjects: stackProjects,
        );
        _visibleTasks = filtered;
        _projects = projects;
        _dependencies = deps;
        _positions = positions;
        _stackProjects = stackProjects;

        _focusTaskIfNeeded(positions);

        final rawForSize = FlowchartLayout.positionsFor(
          tasks: filtered,
          projects: projects,
          stackProjectsVertically: stackProjects,
        );
        var canvasSize = FlowchartLayout.canvasSize(rawForSize);
        for (final offset in positions.values) {
          canvasSize = Size(
            canvasSize.width < offset.dx + FlowchartLayout.nodeWidth + 80
                ? offset.dx + FlowchartLayout.nodeWidth + 80
                : canvasSize.width,
            canvasSize.height <
                    offset.dy +
                        FlowchartLayout.nodeHeight +
                        (FlowchartNode.portInset * 2) +
                        80
                ? offset.dy +
                    FlowchartLayout.nodeHeight +
                    (FlowchartNode.portInset * 2) +
                    80
                : canvasSize.height,
          );
        }

        final visibleIds = filtered.map((t) => t.id).toSet();
        final completedIds = {
          for (final t in filtered)
            if (t.isCompleted) t.id,
        };

        Offset? linkStart;
        Offset? linkEnd = _linkPreviewEnd;
        if (_linkingFromId != null) {
          final pos = positions[_linkingFromId];
          if (pos != null) {
            final shifted = pos.translate(0, FlowchartNode.portInset);
            linkStart = _linkMode == _LinkMode.prerequisite
                ? FlowchartLayout.topAnchor(shifted)
                : FlowchartLayout.bottomAnchor(shifted);
          }
        } else if (_draggingTaskId != null && _linkHoverTargetId != null) {
          // Preview parent→child cord while dropping a card onto another.
          final fromPos = positions[_draggingTaskId];
          if (fromPos != null) {
            linkStart = FlowchartLayout.bottomAnchor(
              fromPos.translate(0, FlowchartNode.portInset),
            );
            final toPos = positions[_linkHoverTargetId];
            if (toPos != null) {
              linkEnd = FlowchartLayout.topAnchor(
                toPos.translate(0, FlowchartNode.portInset),
              );
            }
          }
        }

        return ColoredBox(
          color: colors.canvas,
          child: Stack(
            children: [
              InteractiveViewer(
                key: _viewerKey,
                transformationController: _transformationController,
                constrained: false,
                boundaryMargin: const EdgeInsets.all(double.infinity),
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
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (details) => _onCanvasTap(details.localPosition),
                          child: CustomPaint(
                            painter: FlowchartCanvasPainter(
                              positions: {
                                for (final entry in positions.entries)
                                  entry.key: entry.value.translate(
                                    0,
                                    FlowchartNode.portInset,
                                  ),
                              },
                              dependencies: deps,
                              visibleTaskIds: visibleIds,
                              completedIds: completedIds,
                              blockedIds: blocked,
                              gridDotColor: colors.gridDot,
                              edgeColor: AppColors.edgeBlue,
                              edgeMutedColor: colors.edgeMuted,
                              selectedDependencyId: _selectedDependencyId,
                              linkPreviewStart: linkStart,
                              linkPreviewEnd: linkEnd,
                            ),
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
                            fatherCount: fatherCounts[task.id] ?? 0,
                            childCount: childCounts[task.id] ?? 0,
                            isBlocked: blocked.contains(task.id),
                            isGateTask: gateTaskIds.contains(task.id),
                            isSelected: _selectedTaskId == task.id,
                            isDragging: _draggingTaskId == task.id,
                            isChildLinkSource: _linkMode == _LinkMode.child &&
                                _linkingFromId == task.id,
                            isPrerequisiteLinkSource:
                                _linkMode == _LinkMode.prerequisite &&
                                    _linkingFromId == task.id,
                            isLinkTargetHover: _linkHoverTargetId == task.id,
                            isMagicGenerating:
                                magicGenerating.contains(task.id),
                            completionEnabled: completionEnabled,
                            currentUserId: ref.watch(authUserProvider)?.id,
                            onTap: () {
                              if (_interacting) return;
                              setState(() {
                                _selectedTaskId = task.id;
                                _selectedDependencyId = null;
                              });
                              showTaskEditor(context, task: task);
                            },
                            onToggleCompleted: (value) =>
                                _toggleCompleted(task, value),
                            onMoveStart: (global) {
                              _startMove(
                                task,
                                positions[task.id] ?? Offset.zero,
                                global,
                              );
                            },
                            onMoveUpdate: _updateMove,
                            onMoveEnd: () => _endMove(task),
                            onChildLinkArm: _armLink,
                            onChildLinkStart: (global) =>
                                _startLink(task, _LinkMode.child, global),
                            onChildLinkUpdate: _updateLink,
                            onChildLinkEnd: _endLink,
                            onChildLinkCancel: _cancelLink,
                            onPrerequisiteLinkArm: _armLink,
                            onPrerequisiteLinkStart: (global) => _startLink(
                              task,
                              _LinkMode.prerequisite,
                              global,
                            ),
                            onPrerequisiteLinkUpdate: _updateLink,
                            onPrerequisiteLinkEnd: _endLink,
                            onPrerequisiteLinkCancel: _cancelLink,
                            onCreatePrerequisite: () =>
                                _createPrerequisite(task),
                            onCreateChild: () => _createChild(task),
                            onMagicBreakdown: () =>
                                runMagicBreakdown(context, ref, task),
                            onLinkSubProject: () => _linkSubProject(task),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Padding(
                  // viewPadding survives Scaffold's body MediaQuery rewrite,
                  // so this clears the system navigation bar on edge-to-edge.
                  padding: EdgeInsets.fromLTRB(
                    12,
                    0,
                    12,
                    12 + MediaQuery.viewPaddingOf(context).bottom,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: FloatingActionButton.extended(
                          onPressed: _arranging ? null : _autoArrange,
                          backgroundColor: colors.background,
                          foregroundColor: colors.textPrimary,
                          elevation: 2,
                          icon: _arranging
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.account_tree_outlined,
                                  size: 20,
                                ),
                          label: Text(
                            _arranging ? 'Arranging…' : 'Arrange',
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Material(
                        color: colors.background.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Text(
                            'Drag a card onto another to join (dragged = parent) · Tap ↑ / + to add · Drag ports to link · Tap a line to reverse, insert, or delete',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ],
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
