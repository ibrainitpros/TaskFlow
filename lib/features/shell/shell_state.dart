import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/models.dart';

enum ContentViewMode { flowchart, list }

const _sidebarVisibleKey = 'sidebar_visible';

class ShellState {
  const ShellState({
    this.selectedNavId = 'actual',
    this.viewMode = ContentViewMode.list,
    this.showCompleted = true,
    this.sidebarVisible = true,
    this.focusedTaskId,
    this.focusToken = 0,
  });

  final String selectedNavId;
  final ContentViewMode viewMode;
  final bool showCompleted;

  /// Wide-layout lateral menu. Hidden frees canvas space (foldables).
  final bool sidebarVisible;

  /// Task the flowchart should select and center on (from search).
  final String? focusedTaskId;

  /// Bumps when the same task is focused again so listeners re-run.
  final int focusToken;

  ShellState copyWith({
    String? selectedNavId,
    ContentViewMode? viewMode,
    bool? showCompleted,
    bool? sidebarVisible,
    String? focusedTaskId,
    int? focusToken,
    bool clearFocusedTaskId = false,
  }) {
    return ShellState(
      selectedNavId: selectedNavId ?? this.selectedNavId,
      viewMode: viewMode ?? this.viewMode,
      showCompleted: showCompleted ?? this.showCompleted,
      sidebarVisible: sidebarVisible ?? this.sidebarVisible,
      focusedTaskId:
          clearFocusedTaskId ? null : (focusedTaskId ?? this.focusedTaskId),
      focusToken: focusToken ?? this.focusToken,
    );
  }
}

class ShellNotifier extends Notifier<ShellState> {
  @override
  ShellState build() {
    _restoreSidebarVisible();
    return const ShellState();
  }

  Future<void> _restoreSidebarVisible() async {
    final prefs = await SharedPreferences.getInstance();
    if (!prefs.containsKey(_sidebarVisibleKey)) return;
    final visible = prefs.getBool(_sidebarVisibleKey)!;
    if (visible != state.sidebarVisible) {
      state = state.copyWith(sidebarVisible: visible);
    }
  }

  void selectNav(String id) {
    state = state.copyWith(selectedNavId: id);
  }

  void setViewMode(ContentViewMode mode) {
    state = state.copyWith(viewMode: mode);
  }

  void toggleShowCompleted(bool value) {
    state = state.copyWith(showCompleted: value);
  }

  Future<void> setSidebarVisible(bool visible) async {
    if (visible == state.sidebarVisible) return;
    state = state.copyWith(sidebarVisible: visible);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_sidebarVisibleKey, visible);
  }

  Future<void> toggleSidebar() => setSidebarVisible(!state.sidebarVisible);

  /// Opens the task's project flowchart and asks the view to center on it.
  void openTaskInFlowchart(Task task) {
    state = state.copyWith(
      selectedNavId: task.projectId,
      viewMode: ContentViewMode.flowchart,
      showCompleted: task.isCompleted ? true : state.showCompleted,
      focusedTaskId: task.id,
      focusToken: state.focusToken + 1,
    );
  }

  void clearFocusedTask() {
    if (state.focusedTaskId == null) return;
    state = state.copyWith(clearFocusedTaskId: true);
  }
}

final shellProvider = NotifierProvider<ShellNotifier, ShellState>(
  ShellNotifier.new,
);
