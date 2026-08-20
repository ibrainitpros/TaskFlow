import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _spicinessKey = 'magic_todo_spiciness';

/// Global Magic ToDo breakdown detail (1 = high-level, 5 = micro-steps).
class SpicinessNotifier extends Notifier<int> {
  @override
  int build() {
    _restore();
    return 3;
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getInt(_spicinessKey);
    if (stored == null) return;
    final clamped = stored.clamp(1, 5);
    if (clamped != state) state = clamped;
  }

  Future<void> setSpiciness(int value) async {
    final next = value.clamp(1, 5);
    if (state == next) return;
    state = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_spicinessKey, next);
  }
}

final spicinessProvider =
    NotifierProvider<SpicinessNotifier, int>(SpicinessNotifier.new);
