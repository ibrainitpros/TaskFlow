import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/due_date_format.dart';
import '../../data/models/models.dart';

class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.tagsById,
    required this.onToggleCompleted,
    required this.onOpen,
  });

  final Task task;
  final Map<String, Tag> tagsById;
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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Material(
        color: highlight,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 28,
                  height: 28,
                  child: Checkbox(
                    value: task.isCompleted,
                    onChanged: (value) {
                      if (value != null) onToggleCompleted(value);
                    },
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    side: const BorderSide(
                      color: AppColors.divider,
                      width: 1.5,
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
                          style: titleStyle,
                        ),
                      ),
                      if (dueLabel != null) ...[
                        const SizedBox(width: 12),
                        Text(
                          dueLabel,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                        ),
                      ],
                      if (task.isDelegated) ...[
                        const SizedBox(width: 8),
                        Icon(
                          Icons.person_outline,
                          size: 16,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          task.delegate!,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: AppColors.textSecondary,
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
              ],
            ),
          ),
        ),
      ),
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
    if (tagIds.isEmpty) return const SizedBox(width: 8);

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
