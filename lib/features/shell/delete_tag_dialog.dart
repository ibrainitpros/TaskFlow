import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

Future<bool> confirmDeleteTag(
  BuildContext context, {
  required String tagName,
  required int taskCount,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete tag?'),
      content: Text(
        taskCount == 0
            ? '“$tagName” will be removed permanently.'
            : '“$tagName” will be removed from $taskCount '
                '${taskCount == 1 ? 'task' : 'tasks'} and deleted permanently.',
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
