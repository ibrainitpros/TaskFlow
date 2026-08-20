import 'package:supabase_flutter/supabase_flutter.dart';

GotrueAsyncStorage createPlatformPkceAsyncStorage() {
  return SharedPreferencesGotrueAsyncStorage();
}
