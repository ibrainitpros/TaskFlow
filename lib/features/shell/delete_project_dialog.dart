import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

Future<bool> confirmDeleteProject(
  BuildContext context, {
  required String projectName,
  required int taskCount,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete project?'),
      content: Text(
        taskCount == 0
            ? '“$projectName” will be removed permanently.'
            : '“$projectName” and its $taskCount '
                '${taskCount == 1 ? 'task' : 'tasks'} will be removed permanently.',
        style: const TextStyle(color: AppColors.textPrimary),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(foregroundColor: AppColors.tagRed),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return confirmed == true;
}
