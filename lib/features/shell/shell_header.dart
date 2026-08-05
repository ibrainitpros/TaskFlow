import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/constants/nav_items.dart';
import '../../core/theme/app_colors.dart';
import 'shell_state.dart';

class ShellHeader extends StatelessWidget {
  const ShellHeader({
    super.key,
    required this.navItem,
    required this.viewMode,
    required this.showCompleted,
    required this.onViewModeChanged,
    required this.onShowCompletedChanged,
    required this.onAddPressed,
    this.onSharePressed,
  });

  final NavItem navItem;
  final ContentViewMode viewMode;
  final bool showCompleted;
  final ValueChanged<ContentViewMode> onViewModeChanged;
  final ValueChanged<bool> onShowCompletedChanged;
  final VoidCallback onAddPressed;
  final VoidCallback? onSharePressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(
          bottom: BorderSide(color: AppColors.divider, width: 0.5),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                if (navItem.tagColor != null)
                  Container(
                    width: 12,
                    height: 12,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: navItem.tagColor,
                      shape: BoxShape.circle,
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(
                      navItem.icon,
                      size: 22,
                      color: AppColors.textPrimary,
                    ),
                  ),
                Flexible(
                  child: Text(
                    navItem.label,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
          ),
          _ViewModeToggle(
            viewMode: viewMode,
            onChanged: onViewModeChanged,
          ),
          const SizedBox(width: 12),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Show Completed',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
              ),
              const SizedBox(width: 6),
              CupertinoSwitch(
                value: showCompleted,
                activeTrackColor: AppColors.accent,
                onChanged: onShowCompletedChanged,
              ),
            ],
          ),
          const SizedBox(width: 4),
          if (onSharePressed != null)
            IconButton(
              onPressed: onSharePressed,
              tooltip: 'Share flowchart',
              icon: const Icon(Icons.ios_share_outlined, size: 22),
              color: AppColors.textPrimary,
            ),
          IconButton(
            onPressed: onAddPressed,
            tooltip: 'Add task',
            icon: const Icon(Icons.add, size: 26),
            color: AppColors.textPrimary,
          ),
        ],
      ),
    );
  }
}

class _ViewModeToggle extends StatelessWidget {
  const _ViewModeToggle({
    required this.viewMode,
    required this.onChanged,
  });

  final ContentViewMode viewMode;
  final ValueChanged<ContentViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Segment(
            label: 'Flowchart',
            selected: viewMode == ContentViewMode.flowchart,
            onTap: () => onChanged(ContentViewMode.flowchart),
          ),
          _Segment(
            label: 'List',
            selected: viewMode == ContentViewMode.list,
            onTap: () => onChanged(ContentViewMode.list),
          ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.background : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      elevation: selected ? 0.5 : 0,
      shadowColor: Colors.black26,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: selected
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }
}
