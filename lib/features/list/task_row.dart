import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/due_date_format.dart';
import '../../data/models/models.dart';
import 'list_dependency_links.dart';

class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.tagsById,
    this.isBlocked = false,
    this.fixedHeight,
    this.trailingLaneWidth = 0,
    this.showBottomDivider = false,
    required this.onToggleCompleted,
    required this.onOpen,
  });

  final Task task;
  final Map<String, Tag> tagsById;
  final bool isBlocked;
  final double? fixedHeight;
  final double trailingLaneWidth;
  final bool showBottomDivider;
  final ValueChanged<bool> onToggleCompleted;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final dueLabel = DueDateFormat.format(task.dueAt);
    final highlight = task.colorValue != null
        ? Color(task.colorValue!)
        : Colors.transparent;
    final titleStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: task.isCompleted
              ? AppColors.textMuted
              : AppColors.textPrimary,
          decoration:
              task.isCompleted ? TextDecoration.lineThrough : null,
          fontWeight: FontWeight.w500,
        );
    final isActual = !isBlocked && !task.isCompleted;
    final canToggle = !isBlocked || task.isCompleted;

    final row = Material(
      color: highlight,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            12,
            fixedHeight == null ? 12 : 0,
            8,
            fixedHeight == null ? 12 : 0,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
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
                    color: isActual ? AppColors.accent : AppColors.divider,
                    width: isActual ? 2 : 1.5,
                  ),
                  activeColor: AppColors.accent,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        task.title,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: titleStyle,
                      ),
                    ),
                    if (isBlocked && !task.isCompleted) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.lock_outline,
                        size: 14,
                        color: AppColors.tagOrange,
                      ),
                    ],
                    if (dueLabel != null) ...[
                      const SizedBox(width: 12),
                      Text(
                        dueLabel,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                      ),
                    ],
                    if (task.isDelegated) ...[
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.person_outline,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          task.delegate!,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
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

    final body = fixedHeight == null
        ? row
        : SizedBox(height: fixedHeight, child: row);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        body,
        if (showBottomDivider)
          const Divider(
            height: 1,
            thickness: 1,
            color: AppColors.divider,
            indent: 50,
          ),
      ],
    );
  }
}

class TaskLinkedGroup extends StatelessWidget {
  const TaskLinkedGroup({
    super.key,
    required this.tasks,
    required this.dependencies,
    required this.tagsById,
    required this.blockedIds,
    required this.onToggleCompleted,
    required this.onOpen,
  });

  final List<Task> tasks;
  final List<TaskDependency> dependencies;
  final Map<String, Tag> tagsById;
  final Set<String> blockedIds;
  final void Function(Task task, bool value) onToggleCompleted;
  final ValueChanged<Task> onOpen;

  @override
  Widget build(BuildContext context) {
    final edges = buildListLinkEdges(
      tasks: tasks,
      dependencies: dependencies,
    );
    final laneWidth = listLinkLaneWidth(edges);
    final height = tasks.length * ListDependencyStyle.rowHeight;

    return Stack(
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < tasks.length; i++)
              TaskRow(
                task: tasks[i],
                tagsById: tagsById,
                isBlocked: blockedIds.contains(tasks[i].id),
                fixedHeight: ListDependencyStyle.rowHeight,
                trailingLaneWidth: laneWidth,
                showBottomDivider: i < tasks.length - 1,
                onToggleCompleted: (value) =>
                    onToggleCompleted(tasks[i], value),
                onOpen: () => onOpen(tasks[i]),
              ),
          ],
        ),
        Positioned(
          top: 0,
          right: 0,
          width: laneWidth,
          height: height,
          child: IgnorePointer(
            child: CustomPaint(
              painter: ListDependencyPainter(
                taskCount: tasks.length,
                edges: edges,
                laneWidth: laneWidth,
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
