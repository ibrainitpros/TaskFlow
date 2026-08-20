import 'package:taskflow/core/location/location_resolver.dart';
import 'package:taskflow/core/magic/magic_todo_service.dart';
import 'package:taskflow/core/notifications/task_reminder_service.dart';
import 'package:taskflow/data/database/app_database.dart';
import 'package:taskflow/data/providers.dart';
import 'package:taskflow/data/repositories/project_repository.dart';
import 'package:taskflow/data/repositories/task_repository.dart';
import 'package:taskflow/data/sync/cloud_sync_service.dart';

TaskActions testTaskActions({
  required TaskRepository repository,
  AppDatabase? db,
  ProjectRepository? projectRepository,
  TaskReminderService? reminders,
  LocationResolver? locationResolver,
  CloudSync? sync,
}) {
  assert(
    db != null || projectRepository != null,
    'Provide db or projectRepository for testTaskActions',
  );
  return TaskActions(
    repository: repository,
    projectRepository: projectRepository ?? ProjectRepository(db!),
    reminders: reminders ?? NoopTaskReminderService(),
    locationResolver: locationResolver ?? NoopLocationResolver(),
    sync: sync ?? NoopCloudSync(),
    magic: const NoopMagicTodoClient(),
    readSpiciness: () => 1,
    setGenerating: (_, _) {},
    currentUserId: () => null,
  );
}
