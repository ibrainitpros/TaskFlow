import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../data/models/models.dart';

/// Schedules / cancels local due-date and location reminders for tasks.
abstract class TaskReminderService {
  Future<void> init();

  Future<void> syncTask(Task task);

  Future<void> cancelTask(String taskId);

  Future<void> syncAll(List<Task> tasks);

  Future<void> showLocationReminder(Task task);
}

class NoopTaskReminderService implements TaskReminderService {
  @override
  Future<void> init() async {}

  @override
  Future<void> syncTask(Task task) async {}

  @override
  Future<void> cancelTask(String taskId) async {}

  @override
  Future<void> syncAll(List<Task> tasks) async {}

  @override
  Future<void> showLocationReminder(Task task) async {}
}

class LocalTaskReminderService implements TaskReminderService {
  LocalTaskReminderService({
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  static const _dueChannelId = 'taskflow_due_dates';
  static const _dueChannelName = 'Due date reminders';
  static const _dueChannelDesc = 'Alerts when a TaskFlow task is due';

  static const _locChannelId = 'taskflow_locations';
  static const _locChannelName = 'Location reminders';
  static const _locChannelDesc = 'Alerts when you are near a task location';

  @override
  Future<void> init() async {
    if (_ready) return;

    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('UTC'));
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(android: android, iOS: ios),
    );

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.requestExactAlarmsPermission();
    }

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      await _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    }

    _ready = true;
  }

  @override
  Future<void> syncTask(Task task) async {
    await init();
    await cancelTask(task.id);

    final due = task.dueAt;
    if (task.isCompleted || due == null) return;
    if (!due.isAfter(DateTime.now())) return;

    final when = tz.TZDateTime.from(due, tz.local);
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _dueChannelId,
        _dueChannelName,
        channelDescription: _dueChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    await _plugin.zonedSchedule(
      id: _idFor(task.id),
      scheduledDate: when,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: 'Task due: ${task.title}',
      body: task.notes?.trim().isNotEmpty == true
          ? task.notes!.trim()
          : 'Open TaskFlow to finish this task.',
      payload: task.id,
    );
  }

  @override
  Future<void> showLocationReminder(Task task) async {
    await init();
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _locChannelId,
        _locChannelName,
        channelDescription: _locChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    final place = task.location?.trim().isNotEmpty == true
        ? task.location!.trim()
        : 'this location';
    await _plugin.show(
      id: _locationIdFor(task.id),
      title: 'Nearby: ${task.title}',
      body: 'You are near $place',
      notificationDetails: details,
      payload: task.id,
    );
  }

  @override
  Future<void> cancelTask(String taskId) async {
    await init();
    await _plugin.cancel(id: _idFor(taskId));
    await _plugin.cancel(id: _locationIdFor(taskId));
  }

  @override
  Future<void> syncAll(List<Task> tasks) async {
    await init();
    for (final task in tasks) {
      await syncTask(task);
    }
  }

  static int _idFor(String taskId) => taskId.hashCode & 0x7fffffff;

  static int _locationIdFor(String taskId) =>
      ('loc-$taskId'.hashCode & 0x7fffffff);
}
