import 'package:drift/native.dart';
import 'package:taskflow/data/database/app_database.dart';

/// In-memory Drift database for VM tests (not used on web).
AppDatabase openMemoryDatabase() =>
    AppDatabase.forTesting(NativeDatabase.memory());
