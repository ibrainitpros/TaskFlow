import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

class TaskGroupHeader extends StatelessWidget {
  const TaskGroupHeader({
    super.key,
    required this.title,
    required this.taskCount,
  });

  final String title;
  final int taskCount;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final countLabel = taskCount == 1 ? '1 task' : '$taskCount tasks';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: colors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          Text(
            countLabel,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.textMuted,
                ),
          ),
        ],
      ),
    );
  }
}
