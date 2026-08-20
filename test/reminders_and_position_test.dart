import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/core/location/location_resolver.dart';
import 'package:taskflow/core/notifications/task_reminder_service.dart';
import 'package:taskflow/data/database/app_database.dart';
import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/data/providers.dart';
import 'package:taskflow/data/repositories/task_repository.dart';
import 'package:taskflow/data/seed/seed_data.dart';
import 'package:taskflow/data/sync/cloud_sync_service.dart';

import 'support/memory_database.dart';
import 'support/test_task_actions.dart';

class RecordingReminderService implements TaskReminderService {
  final synced = <String>[];
  final cancelled = <String>[];
  final locationAlerts = <String>[];

  @override
  Future<void> init() async {}

  @override
  Future<void> syncTask(Task task) async {
    synced.add(task.id);
  }

  @override
  Future<void> cancelTask(String taskId) async {
    cancelled.add(taskId);
  }

  @override
  Future<void> syncAll(List<Task> tasks) async {
    for (final task in tasks) {
      await syncTask(task);
    }
  }

  @override
  Future<void> showLocationReminder(Task task) async {
    locationAlerts.add(task.id);
  }
}

void main() {
  late AppDatabase db;
  late TaskRepository repo;
  late RecordingReminderService reminders;
  late TaskActions actions;

  setUp(() async {
    db = openMemoryDatabase();
    await SeedData(db).seed();
    repo = TaskRepository(db);
    reminders = RecordingReminderService();
    actions = testTaskActions(
      repository: repo,
      db: db,
      reminders: reminders,
      locationResolver: AppLocationResolver(),
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('updatePosition persists new coordinates', () async {
    await actions.updatePosition(
      'sv-take-vacation',
      positionX: 333,
      positionY: 222,
    );
    final task = await repo.getById('sv-take-vacation');
    expect(task?.positionX, 333);
    expect(task?.positionY, 222);
  });

  test('saveTask syncs reminder', () async {
    final task = (await repo.getById('sv-airbnb'))!;
    final updated = task.copyWith(
      dueAt: DateTime.now().add(const Duration(days: 2)),
      updatedAt: DateTime.now(),
    );
    await actions.saveTask(updated);
    expect(reminders.synced, contains(task.id));
  });

  test('setCompleted syncs reminder and delete cancels', () async {
    final created = await actions.createTask(
      projectId: SeedIds.houseParty,
      title: 'Temp due',
      dueAt: DateTime.now().add(const Duration(hours: 5)),
    );
    expect(reminders.synced, contains(created.id));

    await actions.setCompleted(created.id, true);
    expect(reminders.synced.where((id) => id == created.id).length, greaterThan(1));

    await actions.deleteTask(created.id);
    expect(reminders.cancelled, contains(created.id));
  });
}
