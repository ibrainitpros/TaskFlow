import 'package:flutter_riverpod/flutter_riverpod.dart';

enum ContentViewMode { flowchart, list }

class ShellState {
  const ShellState({
    this.selectedNavId = 'actual',
    this.viewMode = ContentViewMode.list,
    this.showCompleted = true,
  });

  final String selectedNavId;
  final ContentViewMode viewMode;
  final bool showCompleted;

  ShellState copyWith({
    String? selectedNavId,
    ContentViewMode? viewMode,
    bool? showCompleted,
  }) {
    return ShellState(
      selectedNavId: selectedNavId ?? this.selectedNavId,
      viewMode: viewMode ?? this.viewMode,
      showCompleted: showCompleted ?? this.showCompleted,
    );
  }
}

class ShellNotifier extends StateNotifier<ShellState> {
  ShellNotifier() : super(const ShellState());

  void selectNav(String id) {
    state = state.copyWith(selectedNavId: id);
  }

  void setViewMode(ContentViewMode mode) {
    state = state.copyWith(viewMode: mode);
  }

  void toggleShowCompleted(bool value) {
    state = state.copyWith(showCompleted: value);
  }
}

final shellProvider = StateNotifierProvider<ShellNotifier, ShellState>((ref) {
  return ShellNotifier();
});
