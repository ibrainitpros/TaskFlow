import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';
import 'flowchart_layout.dart';

class FlowchartNode extends StatelessWidget {
  const FlowchartNode({
    super.key,
    required this.task,
    required this.tagsById,
    required this.fatherCount,
    required this.childCount,
    required this.isBlocked,
    this.isGateTask = false,
    required this.isSelected,
    required this.isDragging,
    required this.isChildLinkSource,
    required this.isPrerequisiteLinkSource,
    required this.isLinkTargetHover,
    required this.isMagicGenerating,
    this.completionEnabled = true,
    this.currentUserId,
    required this.onTap,
    required this.onToggleCompleted,
    required this.onMoveStart,
    required this.onMoveUpdate,
    required this.onMoveEnd,
    required this.onChildLinkArm,
    required this.onChildLinkStart,
    required this.onChildLinkUpdate,
    required this.onChildLinkEnd,
    required this.onChildLinkCancel,
    required this.onPrerequisiteLinkArm,
    required this.onPrerequisiteLinkStart,
    required this.onPrerequisiteLinkUpdate,
    required this.onPrerequisiteLinkEnd,
    required this.onPrerequisiteLinkCancel,
    required this.onCreatePrerequisite,
    required this.onCreateChild,
    required this.onMagicBreakdown,
    required this.onLinkSubProject,
  });

  static const double portSize = 26;
  static const double portInset = 18;

  final Task task;
  final Map<String, Tag> tagsById;
  final int fatherCount;
  final int childCount;
  final bool isBlocked;
  final bool isGateTask;
  final bool isSelected;
  final bool isDragging;
  final bool isChildLinkSource;
  final bool isPrerequisiteLinkSource;
  final bool isLinkTargetHover;
  final bool isMagicGenerating;
  final bool completionEnabled;
  final String? currentUserId;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggleCompleted;
  final ValueChanged<Offset> onMoveStart;
  final ValueChanged<Offset> onMoveUpdate;
  final VoidCallback onMoveEnd;
  final VoidCallback onChildLinkArm;
  final ValueChanged<Offset> onChildLinkStart;
  final ValueChanged<Offset> onChildLinkUpdate;
  final ValueChanged<Offset> onChildLinkEnd;
  final VoidCallback onChildLinkCancel;
  final VoidCallback onPrerequisiteLinkArm;
  final ValueChanged<Offset> onPrerequisiteLinkStart;
  final ValueChanged<Offset> onPrerequisiteLinkUpdate;
  final ValueChanged<Offset> onPrerequisiteLinkEnd;
  final VoidCallback onPrerequisiteLinkCancel;
  final VoidCallback onCreatePrerequisite;
  final VoidCallback onCreateChild;
  final VoidCallback onMagicBreakdown;
  final VoidCallback onLinkSubProject;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final brightness = Theme.of(context).brightness;
    final faded = task.isCompleted || isBlocked;
    final highlight = task.colorValue != null
        ? AppColors.adaptHighlight(Color(task.colorValue!), brightness)
        : colors.background;
    final borderColor = isLinkTargetHover
        ? AppColors.tagOrange
        : (isDragging ||
                isSelected ||
                isChildLinkSource ||
                isPrerequisiteLinkSource
            ? AppColors.accent
            : colors.divider);
    final canComplete = completionEnabled &&
        (!isBlocked || task.isCompleted) &&
        (!isGateTask || task.isCompleted) &&
        task.canCompleteBy(currentUserId);
    final isActual = !isBlocked && !task.isCompleted;

    return SizedBox(
      width: FlowchartLayout.nodeWidth,
      height: FlowchartLayout.nodeHeight + (portInset * 2),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: portInset,
            height: FlowchartLayout.nodeHeight,
            child: Opacity(
              opacity: faded && !isDragging ? 0.45 : 1,
              child: GestureDetector(
                onTap: onTap,
                onPanStart: (details) => onMoveStart(details.globalPosition),
                onPanUpdate: (details) => onMoveUpdate(details.globalPosition),
                onPanEnd: (_) => onMoveEnd(),
                onPanCancel: onMoveEnd,
                child: Material(
                  color: highlight,
                  elevation: isDragging ||
                          isSelected ||
                          isChildLinkSource ||
                          isPrerequisiteLinkSource
                      ? 6
                      : 1.5,
                  shadowColor: colors.cardShadow,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: borderColor,
                        width: isSelected ||
                                isDragging ||
                                isChildLinkSource ||
                                isPrerequisiteLinkSource ||
                                isLinkTargetHover
                            ? 2.5
                            : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.drag_indicator,
                          size: 18,
                          color: colors.textMuted,
                        ),
                        if (completionEnabled)
                          SizedBox(
                            width: 26,
                            height: 26,
                            child: Checkbox(
                              value: task.isCompleted,
                              onChanged: canComplete
                                  ? (value) {
                                      if (value != null) {
                                        onToggleCompleted(value);
                                      }
                                    }
                                  : null,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                              side: BorderSide(
                                color: isActual
                                    ? AppColors.accent
                                    : colors.divider,
                                width: isActual ? 2 : 1.5,
                              ),
                              activeColor: AppColors.accent,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                            ),
                          )
                        else
                          const SizedBox(width: 26, height: 26),
                        if (completionEnabled) const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            task.title,
                            softWrap: true,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: task.isCompleted
                                      ? colors.textMuted
                                      : colors.textPrimary,
                                  decoration: task.isCompleted
                                      ? TextDecoration.lineThrough
                                      : null,
                                  fontWeight: FontWeight.w500,
                                  height: 1.25,
                                ),
                          ),
                        ),
                        if (isGateTask && !task.isCompleted)
                          const Padding(
                            padding: EdgeInsets.only(left: 2),
                            child: Icon(
                              Icons.link,
                              size: 14,
                              color: AppColors.accent,
                            ),
                          ),
                        if (isBlocked && !task.isCompleted)
                          const Padding(
                            padding: EdgeInsets.only(left: 2),
                            child: Icon(
                              Icons.lock_outline,
                              size: 14,
                              color: AppColors.tagOrange,
                            ),
                          ),
                        if (task.isDelegated)
                          Padding(
                            padding: const EdgeInsets.only(left: 2),
                            child: Icon(
                              Icons.person_outline,
                              size: 16,
                              color: colors.textSecondary,
                            ),
                          ),
                        for (final tagId in task.tagIds.take(3))
                          Container(
                            width: 7,
                            height: 7,
                            margin: const EdgeInsets.only(left: 3),
                            decoration: BoxDecoration(
                              color: Color(
                                tagsById[tagId]?.colorValue ??
                                    AppColors.tagPurple.toARGB32(),
                              ),
                              shape: BoxShape.circle,
                            ),
                          ),
                        if (isMagicGenerating)
                          const Padding(
                            padding: EdgeInsets.only(left: 2),
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        else
                          IconButton(
                            tooltip: 'Magic breakdown',
                            onPressed: task.title.trim().isEmpty
                                ? null
                                : onMagicBreakdown,
                            icon: const Icon(Icons.auto_awesome, size: 16),
                            color: AppColors.accent,
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                            padding: EdgeInsets.zero,
                          ),
                        PopupMenuButton<_DependencyAction>(
                          tooltip: 'Add prerequisite or child',
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.more_horiz,
                            size: 18,
                            color: colors.textMuted,
                          ),
                          onSelected: (action) {
                            switch (action) {
                              case _DependencyAction.prerequisite:
                                onCreatePrerequisite();
                              case _DependencyAction.child:
                                onCreateChild();
                              case _DependencyAction.subProject:
                                onLinkSubProject();
                            }
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: _DependencyAction.prerequisite,
                              child: Text(
                                fatherCount == 0
                                    ? 'Add prerequisite task'
                                    : 'Add another prerequisite ($fatherCount)',
                              ),
                            ),
                            PopupMenuItem(
                              value: _DependencyAction.child,
                              child: Text(
                                childCount == 0
                                    ? 'Add child task'
                                    : 'Add another child ($childCount)',
                              ),
                            ),
                            const PopupMenuItem(
                              value: _DependencyAction.subProject,
                              child: Text('Create / link sub-project…'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Prerequisite (father) port — tap to create, drag to link existing.
          Positioned(
            left: (FlowchartLayout.nodeWidth / 2) - (portSize / 2),
            top: 0,
            child: _LinkPort(
              tooltip: 'Tap to create prerequisite · Drag to link existing',
              icon: Icons.arrow_upward_rounded,
              isActive: isPrerequisiteLinkSource,
              onTap: onCreatePrerequisite,
              onArm: onPrerequisiteLinkArm,
              onPanStart: onPrerequisiteLinkStart,
              onPanUpdate: onPrerequisiteLinkUpdate,
              onPanEnd: onPrerequisiteLinkEnd,
              onPanCancel: onPrerequisiteLinkCancel,
            ),
          ),
          // Child port — tap to create, drag onto a task (this card = parent).
          Positioned(
            left: (FlowchartLayout.nodeWidth / 2) - (portSize / 2),
            bottom: 0,
            child: _LinkPort(
              tooltip:
                  'Tap to create child · Drag onto a task to make it a child',
              icon: Icons.add,
              isActive: isChildLinkSource,
              onTap: onCreateChild,
              onArm: onChildLinkArm,
              onPanStart: onChildLinkStart,
              onPanUpdate: onChildLinkUpdate,
              onPanEnd: onChildLinkEnd,
              onPanCancel: onChildLinkCancel,
            ),
          ),
        ],
      ),
    );
  }
}

enum _DependencyAction { prerequisite, child, subProject }

class _LinkPort extends StatefulWidget {
  const _LinkPort({
    required this.tooltip,
    required this.icon,
    required this.isActive,
    required this.onTap,
    required this.onArm,
    required this.onPanStart,
    required this.onPanUpdate,
    required this.onPanEnd,
    required this.onPanCancel,
  });

  final String tooltip;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;
  /// Called on pointer down so the canvas can disable pan before drag starts.
  final VoidCallback onArm;
  final ValueChanged<Offset> onPanStart;
  final ValueChanged<Offset> onPanUpdate;
  final ValueChanged<Offset> onPanEnd;
  final VoidCallback onPanCancel;

  @override
  State<_LinkPort> createState() => _LinkPortState();
}

class _LinkPortState extends State<_LinkPort> {
  static const _dragSlop = 8.0;
  static const _visualSize = 18.0;

  Offset? _pointerStart;
  bool _dragging = false;
  bool _armed = false;

  void _reset() {
    _pointerStart = null;
    _dragging = false;
    _armed = false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final active = widget.isActive;
    final ink = active ? AppColors.accent : colors.textMuted;

    return Tooltip(
      message: widget.tooltip,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          _pointerStart = event.position;
          _dragging = false;
          _armed = true;
          widget.onArm();
        },
        onPointerMove: (event) {
          final start = _pointerStart;
          if (start == null) return;
          if (!_dragging && (event.position - start).distance > _dragSlop) {
            _dragging = true;
            widget.onPanStart(event.position);
          } else if (_dragging) {
            widget.onPanUpdate(event.position);
          }
        },
        onPointerUp: (event) {
          if (_dragging) {
            widget.onPanEnd(event.position);
          } else {
            if (_armed) widget.onPanCancel();
            if (_pointerStart != null) widget.onTap();
          }
          _reset();
        },
        onPointerCancel: (_) {
          if (_armed || _dragging) widget.onPanCancel();
          _reset();
        },
        child: SizedBox(
          width: FlowchartNode.portSize,
          height: FlowchartNode.portSize,
          child: Center(
            child: Container(
              width: _visualSize,
              height: _visualSize,
              decoration: BoxDecoration(
                color: active
                    ? AppColors.accent.withValues(alpha: 0.12)
                    : colors.background.withValues(alpha: 0.85),
                shape: BoxShape.circle,
                border: Border.all(
                  color: ink.withValues(alpha: active ? 0.9 : 0.45),
                  width: 1,
                ),
              ),
              child: Icon(widget.icon, size: 12, color: ink),
            ),
          ),
        ),
      ),
    );
  }
}
