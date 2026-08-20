import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart';

/// Opens the persistent TaskFlow database for the current platform.
///
/// Native: SQLite file under the app documents directory.
/// Web: sqlite3 WASM + drift worker (`web/sqlite3.wasm`, `web/drift_worker.js`).
QueryExecutor openConnection() {
  return driftDatabase(
    name: 'taskflow',
    web: DriftWebOptions(
      sqlite3Wasm: Uri.parse('sqlite3.wasm'),
      driftWorker: Uri.parse('drift_worker.js'),
      onResult: (result) {
        if (result.missingFeatures.isNotEmpty) {
          debugPrint(
            'TaskFlow DB using ${result.chosenImplementation} '
            '(missing: ${result.missingFeatures})',
          );
        }
      },
    ),
  );
}
