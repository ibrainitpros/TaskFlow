import 'models/models.dart';

String completionBlockedMessage({
  required Task task,
  required String? currentUserId,
  required Set<String> gateTaskIds,
}) {
  if (!task.canCompleteBy(currentUserId)) {
    final name = task.delegate?.trim();
    if (name != null && name.isNotEmpty) {
      return 'Only $name can mark this task complete';
    }
    return 'Only the assigned teammate can mark this task complete';
  }
  if (gateTaskIds.contains(task.id)) {
    return 'This task completes when its sub-project is done';
  }
  return 'Complete all prerequisite tasks first';
}
