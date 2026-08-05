import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'data/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const ProviderScope(
      child: _TaskFlowBootstrap(),
    ),
  );
}

class _TaskFlowBootstrap extends ConsumerWidget {
  const _TaskFlowBootstrap();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Kick off DB seed + reminder scheduling without blocking first frame.
    ref.watch(databaseReadyProvider);
    ref.watch(remindersReadyProvider);
    ref.watch(locationMonitorReadyProvider);
    return const TaskFlowApp();
  }
}
