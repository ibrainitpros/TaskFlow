/// How a sub-project links to its gate task in the parent project.
enum SubProjectLinkRole {
  /// Sub-project starts when the gate task is active on the parent project.
  parentGate(0),

  /// Sub-project runs in parallel; gate task completes when sub-project is done.
  childGate(1);

  const SubProjectLinkRole(this.value);

  final int value;

  static SubProjectLinkRole? fromValue(int? value) {
    if (value == null) return null;
    for (final role in SubProjectLinkRole.values) {
      if (role.value == value) return role;
    }
    return null;
  }
}

/// Project-level collaboration permissions for invited members.
enum CollaborationMode {
  /// Members may view and complete; owner assigns delegates.
  viewComplete('view_complete'),

  /// Members may view, assign delegates, and complete.
  assignComplete('assign_complete'),

  /// Members may create/edit/delete tasks, assign, and complete.
  fullEdit('full_edit');

  const CollaborationMode(this.wireValue);

  final String wireValue;

  static CollaborationMode fromWire(String? value) {
    for (final mode in CollaborationMode.values) {
      if (mode.wireValue == value) return mode;
    }
    return CollaborationMode.viewComplete;
  }
}

class Project {
  const Project({
    required this.id,
    required this.name,
    this.sortOrder = 0,
    required this.createdAt,
    this.isHidden = false,
    this.vaultCiphertext,
    this.isTemplate = false,
    this.parentProjectId,
    this.linkedTaskId,
    this.linkRole,
    this.collaborationMode = CollaborationMode.viewComplete,
    this.ownerUserId,
  });

  final String id;
  final String name;
  final int sortOrder;
  final DateTime createdAt;
  final bool isHidden;
  final String? vaultCiphertext;
  final bool isTemplate;
  final String? parentProjectId;
  final String? linkedTaskId;
  final SubProjectLinkRole? linkRole;
  final CollaborationMode collaborationMode;
  /// Cloud owner. Null locally means the signed-in user owns the project.
  final String? ownerUserId;

  bool get isSubProject => parentProjectId != null;

  bool get isGateLinked => linkedTaskId != null && linkRole != null;

  bool isOwnedBy(String? currentUserId) {
    if (ownerUserId == null || ownerUserId!.isEmpty) return true;
    if (currentUserId == null) return true;
    return ownerUserId == currentUserId;
  }

  Project copyWith({
    String? name,
    int? sortOrder,
    DateTime? createdAt,
    bool? isHidden,
    String? vaultCiphertext,
    bool? isTemplate,
    String? parentProjectId,
    String? linkedTaskId,
    SubProjectLinkRole? linkRole,
    CollaborationMode? collaborationMode,
    String? ownerUserId,
    bool clearVaultCiphertext = false,
    bool clearParentProjectId = false,
    bool clearLinkedTaskId = false,
    bool clearLinkRole = false,
    bool clearSubProjectLink = false,
    bool clearOwnerUserId = false,
  }) {
    return Project(
      id: id,
      name: name ?? this.name,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      isHidden: isHidden ?? this.isHidden,
      vaultCiphertext: clearVaultCiphertext
          ? null
          : (vaultCiphertext ?? this.vaultCiphertext),
      isTemplate: isTemplate ?? this.isTemplate,
      parentProjectId: clearSubProjectLink || clearParentProjectId
          ? null
          : (parentProjectId ?? this.parentProjectId),
      linkedTaskId: clearSubProjectLink || clearLinkedTaskId
          ? null
          : (linkedTaskId ?? this.linkedTaskId),
      linkRole: clearSubProjectLink || clearLinkRole
          ? null
          : (linkRole ?? this.linkRole),
      collaborationMode: collaborationMode ?? this.collaborationMode,
      ownerUserId: clearOwnerUserId ? null : (ownerUserId ?? this.ownerUserId),
    );
  }
}

class Tag {
  const Tag({
    required this.id,
    required this.name,
    required this.colorValue,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final int colorValue;
  final int sortOrder;
}

class Task {
  const Task({
    required this.id,
    required this.projectId,
    required this.title,
    this.notes,
    this.isCompleted = false,
    this.dueAt,
    this.delegate,
    this.assigneeUserId,
    this.location,
    this.latitude,
    this.longitude,
    this.locationNotified = false,
    this.colorValue,
    this.positionX = 0,
    this.positionY = 0,
    required this.createdAt,
    required this.updatedAt,
    this.tagIds = const [],
    this.isHidden = false,
    this.vaultCiphertext,
  });

  final String id;
  final String projectId;
  final String title;
  final String? notes;
  final bool isCompleted;
  final DateTime? dueAt;
  final String? delegate;
  final String? assigneeUserId;
  final String? location;
  final double? latitude;
  final double? longitude;
  final bool locationNotified;
  final int? colorValue;
  final double positionX;
  final double positionY;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<String> tagIds;
  final bool isHidden;
  final String? vaultCiphertext;

  bool get isDelegated =>
      (delegate != null && delegate!.trim().isNotEmpty) ||
      (assigneeUserId != null && assigneeUserId!.trim().isNotEmpty);

  bool get hasCoordinates => latitude != null && longitude != null;

  /// Whether [userId] may toggle completion for this task.
  bool canCompleteBy(String? userId) {
    final assignee = assigneeUserId?.trim();
    if (assignee == null || assignee.isEmpty) return true;
    return userId != null && userId == assignee;
  }

  Task copyWith({
    String? title,
    String? notes,
    bool? isCompleted,
    DateTime? dueAt,
    String? delegate,
    String? assigneeUserId,
    String? location,
    double? latitude,
    double? longitude,
    bool? locationNotified,
    int? colorValue,
    double? positionX,
    double? positionY,
    DateTime? updatedAt,
    List<String>? tagIds,
    bool? isHidden,
    String? vaultCiphertext,
    bool clearDueAt = false,
    bool clearDelegate = false,
    bool clearAssigneeUserId = false,
    bool clearLocation = false,
    bool clearCoordinates = false,
    bool clearColor = false,
    bool clearNotes = false,
    bool clearVaultCiphertext = false,
  }) {
    return Task(
      id: id,
      projectId: projectId,
      title: title ?? this.title,
      notes: clearNotes ? null : (notes ?? this.notes),
      isCompleted: isCompleted ?? this.isCompleted,
      dueAt: clearDueAt ? null : (dueAt ?? this.dueAt),
      delegate: clearDelegate ? null : (delegate ?? this.delegate),
      assigneeUserId: clearAssigneeUserId
          ? null
          : (assigneeUserId ?? this.assigneeUserId),
      location: clearLocation ? null : (location ?? this.location),
      latitude: clearCoordinates ? null : (latitude ?? this.latitude),
      longitude: clearCoordinates ? null : (longitude ?? this.longitude),
      locationNotified: locationNotified ?? this.locationNotified,
      colorValue: clearColor ? null : (colorValue ?? this.colorValue),
      positionX: positionX ?? this.positionX,
      positionY: positionY ?? this.positionY,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      tagIds: tagIds ?? this.tagIds,
      isHidden: isHidden ?? this.isHidden,
      vaultCiphertext: clearVaultCiphertext
          ? null
          : (vaultCiphertext ?? this.vaultCiphertext),
    );
  }
}

class TaskDependency {
  const TaskDependency({
    required this.id,
    required this.fromTaskId,
    required this.toTaskId,
  });

  final String id;
  final String fromTaskId;
  final String toTaskId;
}

class ProjectMember {
  const ProjectMember({
    required this.ownerUserId,
    required this.projectId,
    required this.memberUserId,
    this.email,
    this.displayName,
    required this.joinedAt,
  });

  final String ownerUserId;
  final String projectId;
  final String memberUserId;
  final String? email;
  final String? displayName;
  final DateTime joinedAt;

  String get label {
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final mail = email?.trim();
    if (mail != null && mail.isNotEmpty) return mail;
    return memberUserId;
  }
}

class ProjectInvite {
  const ProjectInvite({
    required this.id,
    required this.ownerUserId,
    required this.projectId,
    required this.email,
    this.status = 'pending',
    required this.createdAt,
  });

  final String id;
  final String ownerUserId;
  final String projectId;
  final String email;
  final String status;
  final DateTime createdAt;
}

class UserProfile {
  const UserProfile({
    required this.userId,
    required this.email,
    this.displayName,
  });

  final String userId;
  final String email;
  final String? displayName;

  String get label {
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    return email;
  }
}

/// Aggregated counts for sidebar smart lists / overview / tags / projects.
class NavCounts {
  const NavCounts({
    this.actual = 0,
    this.today = 0,
    this.upcoming = 0,
    this.anytime = 0,
    this.delegated = 0,
    this.completed = 0,
    this.byProject = const {},
    this.byTag = const {},
  });

  final int actual;
  final int today;
  final int upcoming;
  final int anytime;
  final int delegated;
  final int completed;
  final Map<String, int> byProject;
  final Map<String, int> byTag;

  int forNavId(String id) {
    switch (id) {
      case 'actual':
        return actual;
      case 'today':
        return today;
      case 'upcoming':
        return upcoming;
      case 'anytime':
        return anytime;
      case 'delegated':
        return delegated;
      case 'completed':
        return completed;
      default:
        return byProject[id] ?? byTag[id] ?? 0;
    }
  }
}
