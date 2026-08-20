import '../models/models.dart';

abstract final class SupabaseMappers {
  static bool asBool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      return normalized == 'true' || normalized == 't' || normalized == '1';
    }
    return false;
  }

  static bool _asBool(Object? value) => asBool(value);

  static Map<String, dynamic> projectToRow(Project project, String userId) {
    return {
      'id': project.id,
      'user_id': userId,
      'name': project.name,
      'sort_order': project.sortOrder,
      'created_at': project.createdAt.toUtc().toIso8601String(),
      'is_hidden': project.isHidden,
      'is_template': project.isTemplate,
      'collaboration_mode': project.collaborationMode.wireValue,
      // Omit nulls so PostgREST uses column defaults / leaves existing values.
      if (project.vaultCiphertext != null)
        'vault_ciphertext': project.vaultCiphertext,
      if (project.parentProjectId != null)
        'parent_project_id': project.parentProjectId,
      if (project.linkedTaskId != null) 'linked_task_id': project.linkedTaskId,
      if (project.linkRole != null) 'link_role': project.linkRole!.value,
    };
  }

  static Project projectFromRow(
    Map<String, dynamic> row, {
    String? currentUserId,
  }) {
    final ownerId = row['user_id'] as String?;
    return Project(
      id: row['id'] as String,
      name: row['name'] as String,
      sortOrder: (row['sort_order'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
      isHidden: row['is_hidden'] as bool? ?? false,
      vaultCiphertext: row['vault_ciphertext'] as String?,
      isTemplate: _asBool(row['is_template']),
      parentProjectId: row['parent_project_id'] as String?,
      linkedTaskId: row['linked_task_id'] as String?,
      linkRole: SubProjectLinkRole.fromValue(
        (row['link_role'] as num?)?.toInt(),
      ),
      collaborationMode: CollaborationMode.fromWire(
        row['collaboration_mode'] as String?,
      ),
      ownerUserId: ownerId == currentUserId ? null : ownerId,
    );
  }

  static Map<String, dynamic> tagToRow(Tag tag, String userId) {
    return {
      'id': tag.id,
      'user_id': userId,
      'name': tag.name,
      'color_value': tag.colorValue,
      'sort_order': tag.sortOrder,
    };
  }

  static Tag tagFromRow(Map<String, dynamic> row) {
    return Tag(
      id: row['id'] as String,
      name: row['name'] as String,
      colorValue: (row['color_value'] as num).toInt(),
      sortOrder: (row['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  static Map<String, dynamic> taskToRow(Task task, String userId) {
    return {
      'id': task.id,
      'user_id': userId,
      'project_id': task.projectId,
      'title': task.title,
      'notes': task.notes,
      'is_hidden': task.isHidden,
      'vault_ciphertext': task.vaultCiphertext,
      'is_completed': task.isCompleted,
      'due_at': task.dueAt?.toUtc().toIso8601String(),
      'delegate': task.delegate,
      'assignee_user_id': task.assigneeUserId,
      'location': task.location,
      'latitude': task.latitude,
      'longitude': task.longitude,
      'location_notified': task.locationNotified,
      'color_value': task.colorValue,
      'position_x': task.positionX,
      'position_y': task.positionY,
      'created_at': task.createdAt.toUtc().toIso8601String(),
      'updated_at': task.updatedAt.toUtc().toIso8601String(),
    };
  }

  static Task taskFromRow(
    Map<String, dynamic> row, {
    List<String> tagIds = const [],
  }) {
    return Task(
      id: row['id'] as String,
      projectId: row['project_id'] as String,
      title: row['title'] as String,
      notes: row['notes'] as String?,
      isHidden: row['is_hidden'] as bool? ?? false,
      vaultCiphertext: row['vault_ciphertext'] as String?,
      isCompleted: row['is_completed'] as bool? ?? false,
      dueAt: row['due_at'] == null
          ? null
          : DateTime.parse(row['due_at'] as String).toLocal(),
      delegate: row['delegate'] as String?,
      assigneeUserId: row['assignee_user_id'] as String?,
      location: row['location'] as String?,
      latitude: (row['latitude'] as num?)?.toDouble(),
      longitude: (row['longitude'] as num?)?.toDouble(),
      locationNotified: row['location_notified'] as bool? ?? false,
      colorValue: (row['color_value'] as num?)?.toInt(),
      positionX: (row['position_x'] as num?)?.toDouble() ?? 0,
      positionY: (row['position_y'] as num?)?.toDouble() ?? 0,
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
      updatedAt: DateTime.parse(row['updated_at'] as String).toLocal(),
      tagIds: tagIds,
    );
  }

  static Map<String, dynamic> taskTagToRow({
    required String taskId,
    required String tagId,
    required String userId,
  }) {
    return {
      'task_id': taskId,
      'tag_id': tagId,
      'user_id': userId,
    };
  }

  static Map<String, dynamic> dependencyToRow(
    TaskDependency dependency,
    String userId,
  ) {
    return {
      'id': dependency.id,
      'user_id': userId,
      'from_task_id': dependency.fromTaskId,
      'to_task_id': dependency.toTaskId,
    };
  }

  static TaskDependency dependencyFromRow(Map<String, dynamic> row) {
    return TaskDependency(
      id: row['id'] as String,
      fromTaskId: row['from_task_id'] as String,
      toTaskId: row['to_task_id'] as String,
    );
  }

  static ProjectMember memberFromRow(
    Map<String, dynamic> row, {
    String? email,
    String? displayName,
  }) {
    return ProjectMember(
      ownerUserId: row['owner_user_id'] as String,
      projectId: row['project_id'] as String,
      memberUserId: row['member_user_id'] as String,
      email: email ?? row['email'] as String?,
      displayName: displayName ?? row['display_name'] as String?,
      joinedAt: row['joined_at'] == null
          ? DateTime.now()
          : DateTime.parse(row['joined_at'] as String).toLocal(),
    );
  }

  static ProjectInvite inviteFromRow(
    Map<String, dynamic> row, {
    String? ownerUserId,
    String? projectId,
  }) {
    String? asString(Object? value) {
      if (value == null) return null;
      if (value is String) return value;
      return value.toString();
    }

    final id = asString(row['id']);
    final email = asString(row['email']);
    final resolvedOwner =
        asString(row['owner_user_id']) ?? ownerUserId;
    final resolvedProject =
        asString(row['project_id']) ?? projectId;
    final createdRaw = asString(row['created_at']);

    if (id == null ||
        email == null ||
        resolvedOwner == null ||
        resolvedProject == null) {
      throw FormatException('Incomplete project invite row: $row');
    }

    return ProjectInvite(
      id: id,
      ownerUserId: resolvedOwner,
      projectId: resolvedProject,
      email: email,
      status: asString(row['status']) ?? 'pending',
      createdAt: createdRaw == null
          ? DateTime.now()
          : DateTime.parse(createdRaw).toLocal(),
    );
  }
}
