import 'package:supabase_flutter/supabase_flutter.dart';

class VaultStatus {
  const VaultStatus({required this.vaultConfigured});

  final bool vaultConfigured;

  factory VaultStatus.fromJson(Map<String, dynamic> json) {
    return VaultStatus(vaultConfigured: json['vault_configured'] == true);
  }
}

class VaultAuthResult {
  const VaultAuthResult({
    required this.ok,
    required this.status,
    this.salt,
    this.wrappedDek,
  });

  final bool ok;
  final VaultStatus status;
  final String? salt;
  final String? wrappedDek;
}

class VaultLockRepository {
  VaultLockRepository(this._client);

  final SupabaseClient _client;

  Future<VaultStatus> status() async {
    final data = await _invoke({'action': 'status'});
    return VaultStatus.fromJson(data);
  }

  Future<VaultAuthResult> vaultSetup({
    required String pin,
    required String salt,
    required String wrappedDek,
  }) async {
    final data = await _invoke({
      'action': 'vault_setup',
      'vault_pin': pin,
      'vault_salt': salt,
      'vault_wrapped_dek': wrappedDek,
    });
    return _authResult(data);
  }

  Future<VaultAuthResult> vaultVerify({required String pin}) async {
    final data = await _invoke({
      'action': 'vault_verify',
      'vault_pin': pin,
    });
    return _authResult(data);
  }

  Future<VaultAuthResult> vaultChange({
    required String currentPin,
    required String newPin,
    required String salt,
    required String wrappedDek,
  }) async {
    final data = await _invoke({
      'action': 'vault_change',
      'vault_pin': currentPin,
      'new_vault_pin': newPin,
      'vault_salt': salt,
      'vault_wrapped_dek': wrappedDek,
    });
    return _authResult(data);
  }

  VaultAuthResult _authResult(Map<String, dynamic> data) {
    return VaultAuthResult(
      ok: data['ok'] == true,
      status: VaultStatus(vaultConfigured: data['vault_configured'] == true),
      salt: data['vault_salt'] as String?,
      wrappedDek: data['vault_wrapped_dek'] as String?,
    );
  }

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    try {
      final response = await _client.functions.invoke(
        'taskflow-vault-lock',
        body: body,
      );

      final data = response.data;
      if (response.status >= 400) {
        final message = data is Map && data['error'] != null
            ? data['error'].toString()
            : 'Vault request failed (${response.status})';
        throw VaultLockException(message, statusCode: response.status);
      }

      if (data is Map<String, dynamic>) return data;
      if (data is Map) return Map<String, dynamic>.from(data);
      return <String, dynamic>{};
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map && details['error'] != null) {
        throw VaultLockException(
          details['error'].toString(),
          statusCode: error.status,
        );
      }
      throw VaultLockException(
        error.reasonPhrase ?? 'Vault request failed',
        statusCode: error.status,
      );
    }
  }
}

class VaultLockException implements Exception {
  VaultLockException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}
