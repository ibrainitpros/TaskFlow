import 'database/app_database.dart';
import 'models/models.dart';

Project projectFromRow(ProjectRow row) => Project(
      id: row.id,
      name: row.name,
      sortOrder: row.sortOrder,
      createdAt: row.createdAt,
    );

Tag tagFromRow(TagRow row) => Tag(
      id: row.id,
      name: row.name,
      colorValue: row.colorValue,
      sortOrder: row.sortOrder,
    );

Task taskFromRow(TaskRow row, {List<String> tagIds = const []}) => Task(
      id: row.id,
      projectId: row.projectId,
      title: row.title,
      notes: row.notes,
      isCompleted: row.isCompleted,
      dueAt: row.dueAt,
      delegate: row.delegate,
      location: row.location,
      latitude: row.latitude,
      longitude: row.longitude,
      locationNotified: row.locationNotified,
      colorValue: row.colorValue,
      positionX: row.positionX,
      positionY: row.positionY,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      tagIds: tagIds,
    );

TaskDependency dependencyFromRow(TaskDependencyRow row) => TaskDependency(
      id: row.id,
      fromTaskId: row.fromTaskId,
      toTaskId: row.toTaskId,
    );
