import 'models/models.dart';

/// Permission helpers for shared projects.
abstract final class CollaborationPermissions {
  static bool canAssign({
    required Project project,
    required String? currentUserId,
  }) {
    if (project.isOwnedBy(currentUserId)) return true;
    return project.collaborationMode == CollaborationMode.assignComplete ||
        project.collaborationMode == CollaborationMode.fullEdit;
  }

  static bool canEditTasks({
    required Project project,
    required String? currentUserId,
  }) {
    if (project.isOwnedBy(currentUserId)) return true;
    return project.collaborationMode == CollaborationMode.fullEdit;
  }

  static bool canManageSharing({
    required Project project,
    required String? currentUserId,
  }) {
    return project.isOwnedBy(currentUserId) &&
        !project.isTemplate &&
        !project.isHidden;
  }

  static bool canCompleteTask({
    required Task task,
    required String? currentUserId,
  }) {
    return task.canCompleteBy(currentUserId);
  }
}
