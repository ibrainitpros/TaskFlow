import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../data/repositories/task_repository.dart';
import '../notifications/task_reminder_service.dart';

/// Watches device location and notifies when near a task's place.
class LocationProximityMonitor {
  LocationProximityMonitor({
    required this.repository,
    required this.reminders,
    this.radiusMeters = 150,
    this.pollInterval = const Duration(seconds: 45),
    this.positionGetter,
  });

  final TaskRepository repository;
  final TaskReminderService reminders;
  final double radiusMeters;
  final Duration pollInterval;
  final Future<Position> Function()? positionGetter;

  Timer? _timer;
  bool _running = false;

  Future<void> start() async {
    if (kIsWeb || _running) return;
    final ready = await _ensurePermission();
    if (!ready) return;
    _running = true;
    await checkNow();
    _timer = Timer.periodic(pollInterval, (_) => checkNow());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _running = false;
  }

  Future<bool> _ensurePermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return false;
    }
    return true;
  }

  Future<void> checkNow() async {
    try {
      final position = await (positionGetter?.call() ??
          Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
            ),
          ));
      final tasks = await repository.getAll();
      for (final task in tasks) {
        if (task.isCompleted ||
            !task.hasCoordinates ||
            task.locationNotified) {
          continue;
        }
        final distance = _haversineMeters(
          position.latitude,
          position.longitude,
          task.latitude!,
          task.longitude!,
        );
        if (distance <= radiusMeters) {
          await reminders.showLocationReminder(task);
          await repository.upsert(
            task.copyWith(
              locationNotified: true,
              updatedAt: DateTime.now(),
            ),
          );
        }
      }
    } catch (_) {
      // Location unavailable — skip this tick.
    }
  }

  static double _haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadius = 6371000.0;
    final dLat = _toRad(lat2 - lat1);
    final dLon = _toRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRad(lat1)) *
            math.cos(_toRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  static double _toRad(double deg) => deg * math.pi / 180;
}
