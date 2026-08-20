import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// In-memory DEK; never persisted.
class VaultDekNotifier extends Notifier<Uint8List?> {
  @override
  Uint8List? build() => null;

  void setDek(Uint8List dek) => state = Uint8List.fromList(dek);

  void clear() => state = null;
}

final vaultDekProvider =
    NotifierProvider<VaultDekNotifier, Uint8List?>(VaultDekNotifier.new);
