import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:taskflow/core/location/location_proximity_monitor.dart';
import 'package:taskflow/core/location/location_resolver.dart';
import 'package:taskflow/core/notifications/task_reminder_service.dart';
import 'package:taskflow/data/database/app_database.dart';
import 'package:taskflow/data/database/connection.dart';
import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/data/providers.dart';
import 'package:taskflow/data/repositories/project_repository.dart';
import 'package:taskflow/data/repositories/task_repository.dart';
import 'package:taskflow/data/seed/seed_data.dart';
import 'package:taskflow/features/export/flowchart_pdf_exporter.dart';

class RecordingReminderService implements TaskReminderService {
  final locationAlerts = <String>[];

  @override
  Future<void> init() async {}

  @override
  Future<void> syncTask(Task task) async {}

  @override
  Future<void> cancelTask(String taskId) async {}

  @override
  Future<void> syncAll(List<Task> tasks) async {}

  @override
  Future<void> showLocationReminder(Task task) async {
    locationAlerts.add(task.id);
  }
}

void main() {
  test('AppLocationResolver maps demo store names', () async {
    final resolver = AppLocationResolver();
    final point = await resolver.resolve('Local Store');
    expect(point?.latitude, 37.7749);
    expect(point?.longitude, -122.4194);
  });

  test('createTask with location stores coordinates', () async {
    final db = AppDatabase.forTesting(openMemoryConnection());
    addTearDown(db.close);
    await SeedData(db).seed();

    final actions = TaskActions(
      repository: TaskRepository(db),
      reminders: NoopTaskReminderService(),
      locationResolver: AppLocationResolver(),
    );

    final created = await actions.createTask(
      projectId: SeedIds.houseParty,
      title: 'Pick up cups',
      location: 'Party Store',
    );

    expect(created.hasCoordinates, isTrue);
    expect(created.latitude, 37.7699);
  });

  test('proximity monitor notifies when nearby', () async {
    final db = AppDatabase.forTesting(openMemoryConnection());
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);
    final reminders = RecordingReminderService();

    final adapter = (await repo.getById('sv-travel-adapter'))!;
    expect(adapter.hasCoordinates, isTrue);

    final monitor = LocationProximityMonitor(
      repository: repo,
      reminders: reminders,
      radiusMeters: 200,
      positionGetter: () async => Position(
        latitude: adapter.latitude!,
        longitude: adapter.longitude!,
        timestamp: DateTime.now(),
        accuracy: 5,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      ),
    );

    await monitor.checkNow();
    expect(reminders.locationAlerts, contains('sv-travel-adapter'));
    final updated = await repo.getById('sv-travel-adapter');
    expect(updated?.locationNotified, isTrue);
  });

  test('flowchart PDF exporter returns bytes', () async {
    final db = AppDatabase.forTesting(openMemoryConnection());
    addTearDown(db.close);
    await SeedData(db).seed();
    final repo = TaskRepository(db);
    final tasks = (await repo.getAll())
        .where((t) => t.projectId == SeedIds.summerVacation)
        .toList();
    final deps = await repo.getDependencies();

    final bytes = await const FlowchartPdfExporter().build(
      title: 'Summer Vacation',
      tasks: tasks,
      projects: await ProjectRepository(db).getAll(),
      dependencies: deps,
    );

    expect(bytes.length, greaterThan(100));
    // PDF magic header
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
}
