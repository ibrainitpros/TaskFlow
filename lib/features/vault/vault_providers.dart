import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/security/vault_crypto.dart';
import '../../data/providers.dart';
import '../../features/auth/auth_providers.dart';
import '../shell/shell_state.dart';
import 'vault_dek_provider.dart';
import 'vault_lock_repository.dart';
import 'vault_visibility.dart';

/// Outcome of a calculator `=` press for vault commands.
class VaultPinOutcome {
  const VaultPinOutcome({
    required this.closeSheet,
    this.snackbarMessage,
  });

  final bool closeSheet;
  final String? snackbarMessage;

  static const rejected = VaultPinOutcome(closeSheet: false);
  static const accepted = VaultPinOutcome(closeSheet: true);
}

/// Whether hidden projects/tasks are currently visible.
final vaultRevealedProvider =
    NotifierProvider<VaultRevealNotifier, bool>(VaultRevealNotifier.new);

class VaultRevealNotifier extends Notifier<bool> {
  @override
  bool build() {
    ref.listen(authUserProvider, (previous, next) {
      if (previous?.id != next?.id || next == null) {
        conceal();
      }
    });
    return false;
  }

  void reveal() => state = true;

  void conceal() {
    state = false;
    ref.read(vaultDekProvider.notifier).clear();
  }
}

final vaultCryptoProvider = Provider<VaultCrypto>((ref) => VaultCrypto());

final vaultLockRepositoryProvider = Provider<VaultLockRepository>((ref) {
  return VaultLockRepository(Supabase.instance.client);
});

final vaultStatusProvider = FutureProvider<VaultStatus>((ref) async {
  ref.watch(authUserProvider);
  return ref.read(vaultLockRepositoryProvider).status();
});

final vaultControllerProvider = Provider<VaultController>((ref) {
  return VaultController(ref);
});

class VaultController {
  VaultController(this._ref);

  final Ref _ref;

  VaultLockRepository get _repository =>
      _ref.read(vaultLockRepositoryProvider);

  VaultCrypto get _crypto => _ref.read(vaultCryptoProvider);

  bool get isRevealed => _ref.read(vaultRevealedProvider);

  Uint8List? get dek => _ref.read(vaultDekProvider);

  Future<bool> get isConfigured async {
    final status = await _ref.read(vaultStatusProvider.future);
    return status.vaultConfigured;
  }

  void conceal() => _ref.read(vaultRevealedProvider.notifier).conceal();

  /// Locks the vault and navigates away from a hidden project if needed.
  void concealAndRedirect({String? knownHiddenNavId}) {
    final navId = _ref.read(shellProvider).selectedNavId;
    final onHiddenProject = knownHiddenNavId != null
        ? navId == knownHiddenNavId
        : (_ref.read(projectsProvider).value ?? const [])
            .any((p) => p.id == navId && p.isHidden);
    conceal();
    if (onHiddenProject) {
      _ref.read(shellProvider.notifier).selectNav('actual');
    }
  }

  /// Calculator icon: panic lock when revealed; otherwise open the sheet.
  bool handleCalculatorTap() {
    if (isRevealed) {
      concealAndRedirect();
      HapticFeedback.mediumImpact();
      return true;
    }
    return false;
  }

  Future<VaultPinOutcome> handleMainEquals({
    String? vaultPin,
    String? changeFromPin,
    String? changeToPin,
  }) async {
    try {
      if (changeFromPin != null && changeToPin != null) {
        final changed = await _tryChangePin(changeFromPin, changeToPin);
        return changed
            ? VaultPinOutcome.accepted
            : VaultPinOutcome.rejected;
      }

      if (vaultPin == null) return VaultPinOutcome.rejected;
      if (_crypto.isWeakPin(vaultPin)) {
        return const VaultPinOutcome(
          closeSheet: false,
          snackbarMessage:
              'That code is too easy to guess. Try a different 6-digit code.',
        );
      }

      if (isRevealed && dek != null) return VaultPinOutcome.rejected;

      final protectProjectId = await _resolveActiveVisibleProjectId();
      final protectCurrent = protectProjectId != null;
      final configured = await isConfigured;
      final unlocked = configured
          ? await _unlockVault(vaultPin, reveal: !protectCurrent)
          : await _setupVault(vaultPin, reveal: !protectCurrent);
      if (!unlocked) return VaultPinOutcome.rejected;

      if (protectCurrent) {
        await _ref
            .read(vaultVisibilityProvider)
            .protectProject(protectProjectId);
        concealAndRedirect(knownHiddenNavId: protectProjectId);
        HapticFeedback.mediumImpact();
        return const VaultPinOutcome(
          closeSheet: true,
          snackbarMessage: 'Project protected',
        );
      }

      return VaultPinOutcome.accepted;
    } on VaultLockException {
      return const VaultPinOutcome(
        closeSheet: false,
        snackbarMessage:
            'Vault is unavailable. Check your connection and try again.',
      );
    }
  }

  Future<String?> _resolveActiveVisibleProjectId() async {
    final navId = _ref.read(shellProvider).selectedNavId;
    final projects = _ref.read(projectsProvider).value ??
        await _ref.read(projectRepositoryProvider).getAll();
    final tags = _ref.read(tagsProvider).value ??
        await _ref.read(tagRepositoryProvider).getAll();
    return resolveActiveVisibleProjectId(
      selectedNavId: navId,
      projects: projects,
      tags: tags,
    );
  }

  Future<bool> _setupVault(String pin, {bool reveal = true}) async {
    final salt = _crypto.generateSalt();
    final newDek = _crypto.generateDek();
    final kek = await _crypto.deriveKek(pin, salt);
    final wrapped = await _crypto.wrapDek(dek: newDek, kek: kek);

    final result = await _repository.vaultSetup(
      pin: pin,
      salt: _crypto.encodeSalt(salt),
      wrappedDek: wrapped,
    );
    if (!result.ok) return false;

    _ref.invalidate(vaultStatusProvider);
    _ref.read(vaultDekProvider.notifier).setDek(newDek);
    if (reveal) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      HapticFeedback.lightImpact();
      _ref.read(vaultRevealedProvider.notifier).reveal();
      await _ref.read(vaultVisibilityProvider).migrateLegacyHidden();
    }
    return true;
  }

  Future<bool> _unlockVault(String pin, {bool reveal = true}) async {
    final result = await _repository.vaultVerify(pin: pin);
    if (!result.ok || result.salt == null || result.wrappedDek == null) {
      return false;
    }

    final salt = _crypto.decodeSalt(result.salt);
    if (salt == null) return false;
    final kek = await _crypto.deriveKek(pin, salt);
    final unwrapped = await _crypto.unwrapDek(
      wrappedDek: result.wrappedDek!,
      kek: kek,
    );
    if (unwrapped == null) return false;

    _ref.read(vaultDekProvider.notifier).setDek(unwrapped);
    if (reveal) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      HapticFeedback.lightImpact();
      _ref.read(vaultRevealedProvider.notifier).reveal();
      await _ref.read(vaultVisibilityProvider).migrateLegacyHidden();
    }
    return true;
  }

  Future<bool> _tryChangePin(String from, String to) async {
    final configured = await isConfigured;
    if (!configured) return false;
    if (_crypto.isWeakPin(to)) return false;

    if (dek == null) {
      final unlocked = await _unlockVault(from);
      if (!unlocked) return false;
    } else {
      final verify = await _repository.vaultVerify(pin: from);
      if (!verify.ok) return false;
    }

    final currentDek = _ref.read(vaultDekProvider);
    if (currentDek == null) return false;

    final salt = _crypto.generateSalt();
    final kek = await _crypto.deriveKek(to, salt);
    final wrapped = await _crypto.wrapDek(dek: currentDek, kek: kek);

    final result = await _repository.vaultChange(
      currentPin: from,
      newPin: to,
      salt: _crypto.encodeSalt(salt),
      wrappedDek: wrapped,
    );
    if (!result.ok) return false;

    await Future<void>.delayed(const Duration(milliseconds: 200));
    HapticFeedback.mediumImpact();
    return true;
  }
}
