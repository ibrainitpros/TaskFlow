import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService();
});

/// Current session; rebuilds on sign-in / sign-out / token refresh.
final authSessionProvider = StreamProvider<Session?>((ref) async* {
  final auth = ref.watch(authServiceProvider);
  yield auth.currentSession;
  await for (final event in auth.onAuthStateChange) {
    yield event.session;
  }
});

final isAuthenticatedProvider = Provider<bool>((ref) {
  return ref.watch(authSessionProvider).asData?.value != null;
});

final authUserProvider = Provider<User?>((ref) {
  return ref.watch(authSessionProvider).asData?.value?.user;
});
