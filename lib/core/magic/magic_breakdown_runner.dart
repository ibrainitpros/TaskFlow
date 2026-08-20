import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';
import 'magic_todo_service.dart';

/// Asks the user to confirm before running Magic ToDo.
Future<bool> confirmMagicBreakdown(
  BuildContext context, {
  required String taskTitle,
}) async {
  final title = taskTitle.trim().isEmpty ? 'this task' : '“${taskTitle.trim()}”';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Run Magic ToDo?'),
      content: Text(
        'Break down $title into prerequisite steps? '
        'This may create, reorder, or remove generated tasks.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Break down'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Runs Magic breakdown (+ refine) and shows a SnackBar on success/failure.
Future<void> runMagicBreakdown(
  BuildContext context,
  WidgetRef ref,
  Task task, {
  bool alreadyConfirmed = false,
}) async {
  if (!alreadyConfirmed) {
    final ok = await confirmMagicBreakdown(
      context,
      taskTitle: task.title,
    );
    if (!ok || !context.mounted) return;
  }

  try {
    final result =
        await ref.read(taskActionsProvider).magicBreakdown(task);
    if (!context.mounted) return;

    final kept = result.steps.length;
    final deleted = result.deletedCount;
    final buffer = StringBuffer();
    if (kept == 0 && deleted == 0) {
      buffer.write('Magic ToDo finished');
    } else if (kept == 1) {
      buffer.write('Kept 1 Magic step');
    } else {
      buffer.write('Kept $kept Magic steps');
    }
    if (deleted > 0) {
      buffer.write(
        deleted == 1
            ? ' · removed 1 duplicate'
            : ' · removed $deleted duplicates',
      );
    }
    if (result.summary.isNotEmpty) {
      buffer.write(' · ${result.summary}');
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(buffer.toString()),
        duration: const Duration(seconds: 3),
      ),
    );
  } on MagicTodoException catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(e.message)),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Magic ToDo failed: $e')),
    );
  }
}
