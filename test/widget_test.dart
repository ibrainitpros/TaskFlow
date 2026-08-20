import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/core/magic/magic_todo_service.dart';
import 'package:taskflow/core/notifications/task_reminder_service.dart';
import 'package:taskflow/data/database/app_database.dart';
import 'package:taskflow/data/providers.dart';
import 'package:taskflow/data/seed/seed_data.dart';
import 'package:taskflow/data/sync/cloud_sync_service.dart';
import 'package:taskflow/features/flowchart/flowchart_node.dart';
import 'package:taskflow/core/theme/app_theme.dart';
import 'package:taskflow/features/shell/app_shell.dart';
import 'package:taskflow/features/vault/vault_lock_repository.dart';
import 'package:taskflow/features/vault/vault_providers.dart';
import 'package:taskflow/features/vault/vault_visibility.dart';

import 'support/memory_database.dart';

void main() {
  Future<AppDatabase> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = openMemoryDatabase();
    await SeedData(db).seed();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          taskReminderProvider.overrideWithValue(NoopTaskReminderService()),
          cloudSyncProvider.overrideWithValue(NoopCloudSync()),
          magicTodoServiceProvider.overrideWithValue(const NoopMagicTodoClient()),
          sessionReadyProvider.overrideWith((ref) async {}),
          databaseReadyProvider.overrideWith((ref) async {}),
          visibleProjectsProvider.overrideWith((ref) async {
            return ref.watch(projectsProvider).value ?? const [];
          }),
          visibleTasksProvider.overrideWith((ref) async {
            return ref.watch(tasksProvider).value ?? const [];
          }),
          vaultStatusProvider.overrideWith((ref) async {
            return const VaultStatus(vaultConfigured: false);
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          home: const AppShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return db;
  }

  Future<void> disposeApp(WidgetTester tester, AppDatabase db) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    await db.close();
  }

  testWidgets('List view shows seeded tasks grouped by project', (tester) async {
    final db = await pumpApp(tester);

    expect(find.text('Actual'), findsWidgets);
    expect(find.text('List'), findsOneWidget);
    expect(find.text('Take a vacation'), findsOneWidget);
    expect(find.text('Schedule casting session'), findsOneWidget);

    await tester.tap(find.text('Today').first);
    await tester.pumpAndSettle();
    expect(find.text('Schedule casting session'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('Toggling checkbox marks task completed', (tester) async {
    final db = await pumpApp(tester);

    final checkbox = find.descendant(
      of: find.widgetWithText(InkWell, 'Take a vacation'),
      matching: find.byType(Checkbox),
    );
    expect(checkbox, findsOneWidget);
    expect(tester.widget<Checkbox>(checkbox).value, isFalse);

    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    expect(find.text('Take a vacation'), findsNothing);

    await disposeApp(tester, db);
  });

  testWidgets('Flowchart shows project nodes and InteractiveViewer', (tester) async {
    final db = await pumpApp(tester);

    await tester.tap(find.text('Summer Vacation').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flowchart'));
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.byType(FlowchartNode), findsWidgets);
    expect(find.text('Take a vacation'), findsOneWidget);
    expect(find.text('Book flights'), findsOneWidget);
    expect(find.text('Laptop charger'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('Header + opens create task editor', (tester) async {
    final db = await pumpApp(tester);

    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();

    expect(find.text('Create task'), findsOneWidget);
    expect(find.text('Add notes…'), findsOneWidget);

    final titleField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'Task title',
    );
    expect(titleField, findsOneWidget);
    await tester.enterText(titleField, 'Buy souvenirs');
    await tester.tap(find.text('Create task'));
    await tester.pumpAndSettle();

    expect(find.text('Buy souvenirs'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('Opening a task shows editor with notes field', (tester) async {
    final db = await pumpApp(tester);

    await tester.tap(find.text('Summer Vacation').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Travel adapter'));
    await tester.pumpAndSettle();

    expect(find.text('Save'), findsOneWidget);
    expect(
      find.text('Not sure if we need one or multiple'),
      findsOneWidget,
    );

    await disposeApp(tester, db);
  });
}
