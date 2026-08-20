import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/supabase/supabase_config.dart';
import 'core/supabase/web_gotrue_async_storage.dart';
import 'data/providers.dart';
import 'features/auth/auth_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
    authOptions: FlutterAuthClientOptions(
      // Web OAuth/PKCE must not use SharedPreferences method channels.
      pkceAsyncStorage: kIsWeb ? createPkceAsyncStorage() : null,
    ),
  );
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
    final session = ref.watch(authSessionProvider);
    // Only warm local services after auth; sync runs via sessionReadyProvider.
    if (session.asData?.value != null) {
      ref.watch(sessionReadyProvider);
      ref.watch(remindersReadyProvider);
      ref.watch(locationMonitorReadyProvider);
    }
    return const TaskFlowApp();
  }
}
