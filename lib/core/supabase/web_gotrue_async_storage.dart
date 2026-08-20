import 'package:supabase_flutter/supabase_flutter.dart';

import 'web_gotrue_async_storage_stub.dart'
    if (dart.library.js_interop) 'web_gotrue_async_storage_web.dart';

/// PKCE verifier storage that avoids SharedPreferences method channels on web.
GotrueAsyncStorage createPkceAsyncStorage() => createPlatformPkceAsyncStorage();
