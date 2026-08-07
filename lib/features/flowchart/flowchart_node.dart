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
    required this.isSelected,
    required this.isDragging,
    required this.isChildLinkSource,
    required this.isPrerequisiteLinkSource,
    required this.isLinkTargetHover,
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
  });

  static const double portSize = 26;
  static const double portInset = 18;

  final Task task;
  final Map<String, Tag> tagsById;
  final int fatherCount;
  final int childCount;
  final bool isBlocked;
  final bool isSelected;
  final bool isDragging;
  final bool isChildLinkSource;
  final bool isPrerequisiteLinkSource;
  final bool isLinkTargetHover;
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

  @override
  Widget build(BuildContext context) {
    final faded = task.isCompleted || isBlocked;
    final highlight = task.colorValue != null
        ? Color(task.colorValue!)
        : AppColors.background;
    final borderColor = isLinkTargetHover
        ? AppColors.tagOrange
        : (isDragging ||
                isSelected ||
                isChildLinkSource ||
                isPrerequisiteLinkSource
            ? AppColors.accent
            : AppColors.divider);
    final canComplete = !isBlocked || task.isCompleted;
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
                  shadowColor: Colors.black26,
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
                        const Icon(
                          Icons.drag_indicator,
                          size: 18,
                          color: AppColors.textMuted,
                        ),
                        SizedBox(
                          width: 26,
                          height: 26,
                          child: Checkbox(
                            value: task.isCompleted,
                            onChanged: canComplete
                                ? (value) {
                                    if (value != null) onToggleCompleted(value);
                                  }
                                : null,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                            side: BorderSide(
                              color: isActual
                                  ? AppColors.accent
                                  : AppColors.divider,
                              width: isActual ? 2 : 1.5,
                            ),
                            activeColor: AppColors.accent,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            task.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: task.isCompleted
                                      ? AppColors.textMuted
                                      : AppColors.textPrimary,
                                  decoration: task.isCompleted
                                      ? TextDecoration.lineThrough
                                      : null,
                                  fontWeight: FontWeight.w500,
                                  height: 1.2,
                                ),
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
                          const Padding(
                            padding: EdgeInsets.only(left: 2),
                            child: Icon(
                              Icons.person_outline,
                              size: 16,
                              color: AppColors.textSecondary,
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
                        PopupMenuButton<_DependencyAction>(
                          tooltip: 'Add prerequisite or child',
                          padding: EdgeInsets.zero,
                          icon: const Icon(
                            Icons.more_horiz,
                            size: 18,
                            color: AppColors.textMuted,
                          ),
                          onSelected: (action) {
                            switch (action) {
                              case _DependencyAction.prerequisite:
                                onCreatePrerequisite();
                              case _DependencyAction.child:
                                onCreateChild();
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
              color: isPrerequisiteLinkSource
                  ? AppColors.tagOrange
                  : AppColors.tagPurple,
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
              color: isChildLinkSource ? AppColors.tagOrange : AppColors.accent,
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

enum _DependencyAction { prerequisite, child }

class _LinkPort extends StatefulWidget {
  const _LinkPort({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onTap,
    required this.onArm,
    required this.onPanStart,
    required this.onPanUpdate,
    required this.onPanEnd,
    required this.onPanCancel,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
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
        child: Container(
          width: FlowchartNode.portSize,
          height: FlowchartNode.portSize,
          decoration: BoxDecoration(
            color: widget.color,
            shape: BoxShape.circle,
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
            ],
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: Icon(widget.icon, size: 14, color: Colors.white),
        ),
      ),
    );
  }
}
