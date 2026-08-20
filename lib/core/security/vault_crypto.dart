import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Client-side vault crypto: PBKDF2-HMAC-SHA256 KEK + AES-256-GCM content DEK.
class VaultCrypto {
  VaultCrypto();

  static const _versionPrefix = 'v1:';
  static const pbkdf2Iterations = 210000;
  static const saltLength = 16;
  static const dekLength = 32;
  static const nonceLength = 12;

  static const weakPins = {
    '000000',
    '111111',
    '222222',
    '333333',
    '444444',
    '555555',
    '666666',
    '777777',
    '888888',
    '999999',
    '123456',
    '654321',
    '123123',
    '121212',
    '112233',
  };

  final _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: pbkdf2Iterations,
    bits: 256,
  );
  final _aesGcm = AesGcm.with256bits();
  final _random = Random.secure();

  bool isWeakPin(String pin) => weakPins.contains(pin);

  Uint8List generateSalt() => _randomBytes(saltLength);

  Uint8List generateDek() => _randomBytes(dekLength);

  Future<Uint8List> deriveKek(String pin, Uint8List salt) async {
    final secret = await _pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(pin)),
      nonce: salt,
    );
    final bytes = await secret.extractBytes();
    return Uint8List.fromList(bytes);
  }

  Future<String> wrapDek({
    required Uint8List dek,
    required Uint8List kek,
  }) async {
    final nonce = _randomBytes(nonceLength);
    final box = await _aesGcm.encrypt(
      dek,
      secretKey: SecretKey(kek),
      nonce: nonce,
    );
    final packed = Uint8List.fromList([
      ...nonce,
      ...box.mac.bytes,
      ...box.cipherText,
    ]);
    return base64Url.encode(packed);
  }

  Future<Uint8List?> unwrapDek({
    required String wrappedDek,
    required Uint8List kek,
  }) async {
    try {
      final packed = base64Url.decode(wrappedDek);
      if (packed.length < nonceLength + 16 + 1) return null;
      final nonce = packed.sublist(0, nonceLength);
      final macBytes = packed.sublist(nonceLength, nonceLength + 16);
      final cipherText = packed.sublist(nonceLength + 16);
      final clear = await _aesGcm.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
        secretKey: SecretKey(kek),
      );
      return Uint8List.fromList(clear);
    } catch (_) {
      return null;
    }
  }

  Future<String> encryptPayload(
    Map<String, dynamic> payload,
    Uint8List dek,
  ) async {
    final nonce = _randomBytes(nonceLength);
    final plain = utf8.encode(jsonEncode(payload));
    final box = await _aesGcm.encrypt(
      plain,
      secretKey: SecretKey(dek),
      nonce: nonce,
    );
    final packed = Uint8List.fromList([
      ...nonce,
      ...box.mac.bytes,
      ...box.cipherText,
    ]);
    return '$_versionPrefix${base64Url.encode(packed)}';
  }

  Future<Map<String, dynamic>?> decryptPayload(
    String ciphertext,
    Uint8List dek,
  ) async {
    try {
      if (!ciphertext.startsWith(_versionPrefix)) return null;
      final packed =
          base64Url.decode(ciphertext.substring(_versionPrefix.length));
      if (packed.length < nonceLength + 16 + 1) return null;
      final nonce = packed.sublist(0, nonceLength);
      final macBytes = packed.sublist(nonceLength, nonceLength + 16);
      final cipherText = packed.sublist(nonceLength + 16);
      final clear = await _aesGcm.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
        secretKey: SecretKey(dek),
      );
      final decoded = jsonDecode(utf8.decode(clear));
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return null;
    } catch (_) {
      return null;
    }
  }

  String encodeSalt(Uint8List salt) => base64Url.encode(salt);

  Uint8List? decodeSalt(String? salt) {
    if (salt == null || salt.isEmpty) return null;
    try {
      return Uint8List.fromList(base64Url.decode(salt));
    } catch (_) {
      return null;
    }
  }

  Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return bytes;
  }
}

/// Neutral placeholder shown when hidden content is concealed.
const vaultConcealedLabel = '·';

Map<String, dynamic> projectVaultPayload(ProjectVaultFields fields) => {
      'name': fields.name,
    };

Map<String, dynamic> taskVaultPayload(TaskVaultFields fields) => {
      'title': fields.title,
      if (fields.notes != null) 'notes': fields.notes,
      if (fields.delegate != null) 'delegate': fields.delegate,
      if (fields.location != null) 'location': fields.location,
    };

class ProjectVaultFields {
  const ProjectVaultFields({required this.name});

  final String name;
}

class TaskVaultFields {
  const TaskVaultFields({
    required this.title,
    this.notes,
    this.delegate,
    this.location,
  });

  final String title;
  final String? notes;
  final String? delegate;
  final String? location;
}
