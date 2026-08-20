import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/magic/magic_breakdown_runner.dart';
import '../../core/magic/magic_generating_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/due_date_format.dart';
import '../../data/models/models.dart';
import 'list_dependency_links.dart';

class TaskRow extends ConsumerWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.tagsById,
    this.isBlocked = false,
    this.isGateTask = false,
    this.completionEnabled = true,
    this.currentUserId,
    this.trailingLaneWidth = 0,
    this.showBottomDivider = false,
    required this.onToggleCompleted,
    required this.onOpen,
  });

  final Task task;
  final Map<String, Tag> tagsById;
  final bool isBlocked;
  final bool isGateTask;
  final bool completionEnabled;
  final String? currentUserId;
  final double trailingLaneWidth;
  final bool showBottomDivider;
  final ValueChanged<bool> onToggleCompleted;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final brightness = Theme.of(context).brightness;
    final dueLabel = DueDateFormat.format(task.dueAt);
    final highlight = task.colorValue != null
        ? AppColors.adaptHighlight(Color(task.colorValue!), brightness)
        : Colors.transparent;
    final titleStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: task.isCompleted ? colors.textMuted : colors.textPrimary,
          decoration:
              task.isCompleted ? TextDecoration.lineThrough : null,
          fontWeight: FontWeight.w500,
          height: 1.25,
        );
    final isActual = !isBlocked && !task.isCompleted;
    final canToggle = completionEnabled &&
        (!isBlocked || task.isCompleted) &&
        (!isGateTask || task.isCompleted) &&
        task.canCompleteBy(currentUserId);
    final isGenerating =
        ref.watch(magicGeneratingIdsProvider).contains(task.id);
    final canMagic = !isGenerating && task.title.trim().isNotEmpty;

    final row = Material(
      color: highlight,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (completionEnabled)
                SizedBox(
                  width: 28,
                  height: 28,
                  child: Checkbox(
                    value: task.isCompleted,
                    onChanged: canToggle
                        ? (value) {
                            if (value != null) onToggleCompleted(value);
                          }
                        : null,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    side: BorderSide(
                      color: isActual ? AppColors.accent : colors.divider,
                      width: isActual ? 2 : 1.5,
                    ),
                    activeColor: AppColors.accent,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                )
              else
                const SizedBox(width: 28, height: 28),
              if (completionEnabled) const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            task.title,
                            softWrap: true,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 3,
                            style: titleStyle,
                          ),
                        ),
                        if (isGateTask && !task.isCompleted) ...[
                          const SizedBox(width: 6),
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.link,
                              size: 14,
                              color: AppColors.accent,
                            ),
                          ),
                        ],
                        if (isBlocked && !task.isCompleted) ...[
                          const SizedBox(width: 6),
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.lock_outline,
                              size: 14,
                              color: AppColors.tagOrange,
                            ),
                          ),
                        ],
                        if (task.isDelegated) ...[
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.person_outline,
                              size: 16,
                              color: colors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                task.delegate!,
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: colors.textSecondary,
                                    ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (dueLabel != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        dueLabel,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              if (isGenerating)
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: Padding(
                    padding: EdgeInsets.all(6),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else
                IconButton(
                  tooltip: 'Magic breakdown',
                  onPressed: canMagic
                      ? () => runMagicBreakdown(context, ref, task)
                      : null,
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  color: AppColors.accent,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
              _TagDots(
                tagIds: task.tagIds,
                tagsById: tagsById,
              ),
              if (trailingLaneWidth > 0) SizedBox(width: trailingLaneWidth),
            ],
          ),
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row,
        if (showBottomDivider)
          Divider(
            height: 1,
            thickness: 1,
            color: colors.divider,
            indent: 50,
          ),
      ],
    );
  }
}

class TaskLinkedGroup extends StatefulWidget {
  const TaskLinkedGroup({
    super.key,
    required this.tasks,
    required this.dependencies,
    required this.tagsById,
    required this.blockedIds,
    this.gateTaskIds = const {},
    this.completionEnabled = true,
    this.currentUserId,
    required this.onToggleCompleted,
    required this.onOpen,
  });

  final List<Task> tasks;
  final List<TaskDependency> dependencies;
  final Map<String, Tag> tagsById;
  final Set<String> blockedIds;
  final Set<String> gateTaskIds;
  final bool completionEnabled;
  final String? currentUserId;
  final void Function(Task task, bool value) onToggleCompleted;
  final ValueChanged<Task> onOpen;

  @override
  State<TaskLinkedGroup> createState() => _TaskLinkedGroupState();
}

class _TaskLinkedGroupState extends State<TaskLinkedGroup> {
  late List<GlobalKey> _rowKeys;
  List<double> _rowHeights = const [];

  @override
  void initState() {
    super.initState();
    _rowKeys = List.generate(widget.tasks.length, (_) => GlobalKey());
  }

  @override
  void didUpdateWidget(covariant TaskLinkedGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tasks.length != widget.tasks.length) {
      _rowKeys = List.generate(widget.tasks.length, (_) => GlobalKey());
      _rowHeights = const [];
    }
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final heights = <double>[];
      for (final key in _rowKeys) {
        final box = key.currentContext?.findRenderObject() as RenderBox?;
        heights.add(
          box != null && box.hasSize
              ? box.size.height
              : ListDependencyStyle.rowHeight,
        );
      }
      if (heights.length != _rowHeights.length) {
        setState(() => _rowHeights = heights);
        return;
      }
      for (var i = 0; i < heights.length; i++) {
        if (heights[i] != _rowHeights[i]) {
          setState(() => _rowHeights = heights);
          return;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _scheduleMeasure();
    final edges = buildListLinkEdges(
      tasks: widget.tasks,
      dependencies: widget.dependencies,
    );
    final laneWidth = listLinkLaneWidth(edges);
    final heights = _rowHeights.length == widget.tasks.length
        ? _rowHeights
        : List.filled(widget.tasks.length, ListDependencyStyle.rowHeight);
    final totalHeight = heights.fold<double>(0, (a, b) => a + b);

    return Stack(
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < widget.tasks.length; i++)
              KeyedSubtree(
                key: _rowKeys[i],
                child: TaskRow(
                  task: widget.tasks[i],
                  tagsById: widget.tagsById,
                  isBlocked: widget.blockedIds.contains(widget.tasks[i].id),
                  isGateTask: widget.gateTaskIds.contains(widget.tasks[i].id),
                  completionEnabled: widget.completionEnabled,
                  currentUserId: widget.currentUserId,
                  trailingLaneWidth: laneWidth,
                  showBottomDivider: i < widget.tasks.length - 1,
                  onToggleCompleted: (value) =>
                      widget.onToggleCompleted(widget.tasks[i], value),
                  onOpen: () => widget.onOpen(widget.tasks[i]),
                ),
              ),
          ],
        ),
        Positioned(
          top: 0,
          right: 0,
          width: laneWidth,
          height: totalHeight,
          child: IgnorePointer(
            child: CustomPaint(
              painter: ListDependencyPainter(
                taskCount: widget.tasks.length,
                edges: edges,
                laneWidth: laneWidth,
                rowHeights: heights,
                hubFillColor: context.colors.background,
                lineColor: context.colors.dependencyLine,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TagDots extends StatelessWidget {
  const _TagDots({
    required this.tagIds,
    required this.tagsById,
  });

  final List<String> tagIds;
  final Map<String, Tag> tagsById;

  @override
  Widget build(BuildContext context) {
    if (tagIds.isEmpty) return const SizedBox.shrink();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final id in tagIds.take(4))
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(left: 4),
            decoration: BoxDecoration(
              color: Color(
                tagsById[id]?.colorValue ?? AppColors.tagPurple.toARGB32(),
              ),
              shape: BoxShape.circle,
            ),
          ),
      ],
    );
  }
}
