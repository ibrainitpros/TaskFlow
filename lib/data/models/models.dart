class Project {
  const Project({
    required this.id,
    required this.name,
    this.sortOrder = 0,
    required this.createdAt,
  });

  final String id;
  final String name;
  final int sortOrder;
  final DateTime createdAt;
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
  });

  final String id;
  final String projectId;
  final String title;
  final String? notes;
  final bool isCompleted;
  final DateTime? dueAt;
  final String? delegate;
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

  bool get isDelegated => delegate != null && delegate!.trim().isNotEmpty;

  bool get hasCoordinates => latitude != null && longitude != null;

  Task copyWith({
    String? title,
    String? notes,
    bool? isCompleted,
    DateTime? dueAt,
    String? delegate,
    String? location,
    double? latitude,
    double? longitude,
    bool? locationNotified,
    int? colorValue,
    double? positionX,
    double? positionY,
    DateTime? updatedAt,
    List<String>? tagIds,
    bool clearDueAt = false,
    bool clearDelegate = false,
    bool clearLocation = false,
    bool clearCoordinates = false,
    bool clearColor = false,
    bool clearNotes = false,
  }) {
    return Task(
      id: id,
      projectId: projectId,
      title: title ?? this.title,
      notes: clearNotes ? null : (notes ?? this.notes),
      isCompleted: isCompleted ?? this.isCompleted,
      dueAt: clearDueAt ? null : (dueAt ?? this.dueAt),
      delegate: clearDelegate ? null : (delegate ?? this.delegate),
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
