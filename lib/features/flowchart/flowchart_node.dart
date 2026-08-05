import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';
import 'flowchart_layout.dart';

class FlowchartNode extends StatelessWidget {
  const FlowchartNode({
    super.key,
    required this.task,
    required this.tagsById,
    required this.isBlocked,
    required this.isSelected,
    required this.isDragging,
    required this.isLinkSource,
    required this.isLinkTargetHover,
    required this.onTap,
    required this.onToggleCompleted,
    required this.onMoveStart,
    required this.onMoveUpdate,
    required this.onMoveEnd,
    required this.onLinkStart,
    required this.onLinkUpdate,
    required this.onLinkEnd,
    required this.onLinkCancel,
  });

  final Task task;
  final Map<String, Tag> tagsById;
  final bool isBlocked;
  final bool isSelected;
  final bool isDragging;
  final bool isLinkSource;
  final bool isLinkTargetHover;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggleCompleted;
  final ValueChanged<Offset> onMoveStart;
  final ValueChanged<Offset> onMoveUpdate;
  final VoidCallback onMoveEnd;
  final ValueChanged<Offset> onLinkStart;
  final ValueChanged<Offset> onLinkUpdate;
  final ValueChanged<Offset> onLinkEnd;
  final VoidCallback onLinkCancel;

  @override
  Widget build(BuildContext context) {
    final faded = task.isCompleted || isBlocked;
    final borderColor = isLinkTargetHover
        ? AppColors.tagOrange
        : (isDragging || isSelected || isLinkSource
            ? AppColors.accent
            : (task.colorValue != null
                ? Color(task.colorValue!).withValues(alpha: 0.9)
                : AppColors.divider));

    return Opacity(
      opacity: faded && !isDragging ? 0.45 : 1,
      child: SizedBox(
        width: FlowchartLayout.nodeWidth,
        height: FlowchartLayout.nodeHeight + 18,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: FlowchartLayout.nodeHeight,
              child: GestureDetector(
                onTap: onTap,
                onPanStart: (details) => onMoveStart(details.globalPosition),
                onPanUpdate: (details) => onMoveUpdate(details.globalPosition),
                onPanEnd: (_) => onMoveEnd(),
                onPanCancel: onMoveEnd,
                child: Material(
                  color: AppColors.background,
                  elevation: isDragging || isSelected || isLinkSource ? 6 : 1.5,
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
                                isLinkSource ||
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
                            onChanged: (value) {
                              if (value != null) onToggleCompleted(value);
                            },
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                            side: const BorderSide(
                              color: AppColors.divider,
                              width: 1.5,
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
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Father → child link port (drag cord from here onto another task).
            Positioned(
              left: (FlowchartLayout.nodeWidth / 2) - 14,
              bottom: 0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (details) => onLinkStart(details.globalPosition),
                onPanUpdate: (details) => onLinkUpdate(details.globalPosition),
                onPanEnd: (details) => onLinkEnd(details.globalPosition),
                onPanCancel: onLinkCancel,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: isLinkSource ? AppColors.tagOrange : AppColors.accent,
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
                  child: const Icon(Icons.add, size: 16, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
