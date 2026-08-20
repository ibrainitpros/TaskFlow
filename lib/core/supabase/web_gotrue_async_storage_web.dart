import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:web/web.dart';

GotrueAsyncStorage createPlatformPkceAsyncStorage() {
  return _BrowserGotrueAsyncStorage();
}

class _BrowserGotrueAsyncStorage extends GotrueAsyncStorage {
  Storage get _storage => window.localStorage;

  @override
  Future<String?> getItem({required String key}) async {
    return _storage.getItem(key);
  }

  @override
  Future<void> removeItem({required String key}) async {
    _storage.removeItem(key);
  }

  @override
  Future<void> setItem({required String key, required String value}) async {
    _storage.setItem(key, value);
  }
}
