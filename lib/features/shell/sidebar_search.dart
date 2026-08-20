import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../features/vault/vault_providers.dart';
import 'shell_state.dart';

/// Search field with a floating results panel linking to flowchart tasks.
class SidebarSearch extends ConsumerStatefulWidget {
  const SidebarSearch({
    super.key,
    this.onResultSelected,
  });

  /// Called after a result is chosen (e.g. to close the mobile drawer).
  final VoidCallback? onResultSelected;

  @override
  ConsumerState<SidebarSearch> createState() => _SidebarSearchState();
}

class _SidebarSearchState extends ConsumerState<SidebarSearch> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _layerLink = LayerLink();
  OverlayEntry? _overlay;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onQueryChanged);
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _removeOverlay();
    _controller.removeListener(_onQueryChanged);
    _focusNode.removeListener(_onFocusChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onQueryChanged() {
    setState(() {});
    _syncOverlay();
  }

  void _onFocusChanged() {
    _syncOverlay();
  }

  List<Task> _matches(List<Task> tasks, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return [
      for (final task in tasks)
        if (task.title.toLowerCase().contains(q) ||
            (task.notes?.toLowerCase().contains(q) ?? false) ||
            (task.delegate?.toLowerCase().contains(q) ?? false) ||
            (task.location?.toLowerCase().contains(q) ?? false))
          task,
    ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  }

  void _syncOverlay() {
    final query = _controller.text.trim();
    final shouldShow = _focusNode.hasFocus && query.isNotEmpty;

    if (!shouldShow) {
      _removeOverlay();
      return;
    }

    if (_overlay == null) {
      _overlay = OverlayEntry(builder: _buildOverlay);
      Overlay.of(context).insert(_overlay!);
    } else {
      _overlay!.markNeedsBuild();
    }
  }

  void _removeOverlay() {
    _overlay?.remove();
    _overlay = null;
  }

  void _selectTask(Task task) {
    _controller.clear();
    _focusNode.unfocus();
    _removeOverlay();
    ref.read(shellProvider.notifier).openTaskInFlowchart(task);
    widget.onResultSelected?.call();
  }

  double _fieldWidth() {
    final box = context.findRenderObject() as RenderBox?;
    return box?.size.width ?? 236;
  }

  Widget _buildOverlay(BuildContext overlayContext) {
    final tasks = ref.read(uiTasksProvider).value ?? const [];
    final projects = ref.read(uiProjectsProvider).value ?? const [];
    final projectsById = {for (final p in projects) p.id: p};
    final matches = _matches(tasks, _controller.text);
    final width = _fieldWidth();
    final colors = AppColors.of(context);

    return Positioned.fill(
      child: Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () {
              _focusNode.unfocus();
              _removeOverlay();
            },
          ),
          CompositedTransformFollower(
            link: _layerLink,
            showWhenUnlinked: false,
            offset: const Offset(0, 44),
            child: SizedBox(
              width: width,
              child: Material(
                elevation: 8,
                borderRadius: BorderRadius.circular(10),
                color: colors.background,
                shadowColor: colors.cardShadow,
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: matches.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 16,
                          ),
                          child: Text(
                            'No matching tasks',
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          shrinkWrap: true,
                          itemCount: matches.length,
                          separatorBuilder: (_, _) => Divider(
                            height: 1,
                            color: colors.divider,
                          ),
                          itemBuilder: (context, index) {
                            final task = matches[index];
                            final project = projectsById[task.projectId];
                            return InkWell(
                              onTap: () => _selectTask(task),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.account_tree_outlined,
                                      size: 18,
                                      color: task.isCompleted
                                          ? colors.textMuted
                                          : AppColors.accent,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            task.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: colors.textPrimary,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                              decoration: task.isCompleted
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                            ),
                                          ),
                                          if (project != null) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              project.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: colors.textSecondary,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      Icons.arrow_outward,
                                      size: 16,
                                      color: colors.textMuted,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Keep overlay in sync when the task list updates while open.
    ref.listen(uiTasksProvider, (_, _) {
      if (_overlay != null) _overlay!.markNeedsBuild();
    });

    final colors = context.colors;
    return CompositedTransformTarget(
      link: _layerLink,
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search',
          prefixIcon: Icon(
            Icons.search,
            size: 20,
            color: colors.textSecondary,
          ),
          suffixIcon: _controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  onPressed: () {
                    _controller.clear();
                    _removeOverlay();
                  },
                  icon: Icon(
                    Icons.close,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                ),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
        ),
      ),
    );
  }
}
