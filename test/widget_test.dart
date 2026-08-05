import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/app/app.dart';
import 'package:taskflow/data/database/app_database.dart';
import 'package:taskflow/data/database/connection.dart';
import 'package:taskflow/data/providers.dart';
import 'package:taskflow/data/seed/seed_data.dart';

void main() {
  testWidgets('TaskFlow shell shows Actual and view toggle', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.forTesting(openMemoryConnection());
    await SeedData(db).seed();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: const TaskFlowApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Actual'), findsWidgets);
    expect(find.text('Summer Vacation'), findsOneWidget);
    expect(find.text('Flowchart'), findsOneWidget);
    expect(find.text('List'), findsOneWidget);
    expect(find.text('List placeholder'), findsOneWidget);

    await tester.tap(find.text('Flowchart'));
    await tester.pumpAndSettle();
    expect(find.text('Flowchart placeholder'), findsOneWidget);

    await tester.tap(find.text('Today').first);
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsWidgets);

    // Dispose providers, flush Drift cancel timers, then close DB.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    await db.close();
  });
}
