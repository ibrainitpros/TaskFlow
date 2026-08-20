/// Public Supabase client config (safe to ship; RLS protects data).
/// Never put the service/secret key in the Flutter app.
abstract final class SupabaseConfig {
  static const url = 'https://didmszctfzvbihuvpbxf.supabase.co';
  static const publishableKey =
      'sb_publishable_r-8d1I_yxOYNuM_nEGQPBA_FqL82h7F';

  /// Deep link / OAuth redirect used on mobile and desktop.
  static const authRedirectUrl = 'com.itpros.tasksflow://login-callback/';
}
