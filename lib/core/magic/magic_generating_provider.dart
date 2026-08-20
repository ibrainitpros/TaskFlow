import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Task IDs currently running a Magic ToDo breakdown (ephemeral UI state).
class MagicGeneratingIdsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => {};

  void setGenerating(String taskId, bool generating) {
    if (generating) {
      if (state.contains(taskId)) return;
      state = {...state, taskId};
    } else {
      if (!state.contains(taskId)) return;
      state = {...state}..remove(taskId);
    }
  }

  bool isGenerating(String taskId) => state.contains(taskId);
}

final magicGeneratingIdsProvider =
    NotifierProvider<MagicGeneratingIdsNotifier, Set<String>>(
  MagicGeneratingIdsNotifier.new,
);
