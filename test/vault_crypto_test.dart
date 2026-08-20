import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/core/security/vault_crypto.dart';

void main() {
  late VaultCrypto crypto;

  setUp(() {
    crypto = VaultCrypto();
  });

  test('weak PINs are rejected', () {
    expect(crypto.isWeakPin('123456'), isTrue);
    expect(crypto.isWeakPin('987654'), isFalse);
  });

  test('DEK wrap and unwrap roundtrip', () async {
    const pin = '987654';
    final salt = crypto.generateSalt();
    final dek = crypto.generateDek();
    final kek = await crypto.deriveKek(pin, salt);
    final wrapped = await crypto.wrapDek(dek: dek, kek: kek);
    final unwrapped = await crypto.unwrapDek(wrappedDek: wrapped, kek: kek);
    expect(unwrapped, isNotNull);
    expect(unwrapped, equals(dek));
  });

  test('payload encrypt and decrypt roundtrip', () async {
    final dek = crypto.generateDek();
    final payload = taskVaultPayload(
      const TaskVaultFields(
        title: 'Secret task',
        notes: 'Private notes',
        delegate: 'Alex',
      ),
    );
    final ciphertext = await crypto.encryptPayload(payload, dek);
    expect(ciphertext.startsWith('v1:'), isTrue);

    final decrypted = await crypto.decryptPayload(ciphertext, dek);
    expect(decrypted?['title'], 'Secret task');
    expect(decrypted?['notes'], 'Private notes');
    expect(decrypted?['delegate'], 'Alex');
  });

  test('PIN change keeps ciphertext decryptable with same DEK', () async {
    const oldPin = '246813';
    const newPin = '135792';
    final dek = crypto.generateDek();

    final oldSalt = crypto.generateSalt();
    final oldKek = await crypto.deriveKek(oldPin, oldSalt);
    final oldWrapped = await crypto.wrapDek(dek: dek, kek: oldKek);

    final ciphertext = await crypto.encryptPayload(
      projectVaultPayload(const ProjectVaultFields(name: 'Hidden Project')),
      dek,
    );

    final unwrappedWithOld = await crypto.unwrapDek(
      wrappedDek: oldWrapped,
      kek: oldKek,
    );
    expect(unwrappedWithOld, equals(dek));

    final newSalt = crypto.generateSalt();
    final newKek = await crypto.deriveKek(newPin, newSalt);
    final newWrapped = await crypto.wrapDek(dek: dek, kek: newKek);

    final unwrappedWithNew = await crypto.unwrapDek(
      wrappedDek: newWrapped,
      kek: newKek,
    );
    expect(unwrappedWithNew, equals(dek));

    final restored = await crypto.decryptPayload(ciphertext, dek);
    expect(restored?['name'], 'Hidden Project');
  });

  test('calculator PIN candidate regex accepts 6-12 digits', () {
    expect(RegExp(r'^\d{6,12}$').hasMatch('123456'), isTrue);
    expect(RegExp(r'^\d{6,12}$').hasMatch('12345'), isFalse);
    expect(RegExp(r'^\d{6,12}$').hasMatch('123456789012'), isTrue);
    expect(RegExp(r'^\d{6,12}$').hasMatch('1234567890123'), isFalse);
  });
}
