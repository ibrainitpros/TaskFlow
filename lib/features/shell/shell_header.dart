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
    this.compact = false,
  });

  final NavItem navItem;
  final ContentViewMode viewMode;
  final bool showCompleted;
  final ValueChanged<ContentViewMode> onViewModeChanged;
  final ValueChanged<bool> onShowCompletedChanged;
  final VoidCallback onAddPressed;
  final VoidCallback? onSharePressed;

  /// Narrow layout: title / share / add live in the [AppBar] instead.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 16,
        vertical: 6,
      ),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(
          bottom: BorderSide(color: AppColors.divider, width: 0.5),
        ),
      ),
      child: compact ? _buildCompact(context) : _buildWide(context),
    );
  }

  Widget _buildCompact(BuildContext context) {
    return Row(
      children: [
        _ViewModeToggle(
          viewMode: viewMode,
          onChanged: onViewModeChanged,
        ),
        const Spacer(),
        Tooltip(
          message: 'Show completed',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Completed',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                      height: 1.2,
                    ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 46,
                height: 28,
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: CupertinoSwitch(
                    value: showCompleted,
                    activeTrackColor: AppColors.accent,
                    onChanged: onShowCompletedChanged,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWide(BuildContext context) {
    return Row(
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
        Text(
          'Show Completed',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
                height: 1.2,
              ),
        ),
        const SizedBox(width: 6),
        CupertinoSwitch(
          value: showCompleted,
          activeTrackColor: AppColors.accent,
          onChanged: onShowCompletedChanged,
        ),
        if (onSharePressed != null)
          _HeaderIconButton(
            onPressed: onSharePressed!,
            tooltip: 'Share flowchart',
            icon: Icons.ios_share_outlined,
          ),
        _HeaderIconButton(
          onPressed: onAddPressed,
          tooltip: 'Add task',
          icon: Icons.add,
        ),
      ],
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.onPressed,
    required this.tooltip,
    required this.icon,
  });

  final VoidCallback onPressed;
  final String tooltip;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      style: IconButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.all(6),
        minimumSize: const Size(36, 36),
        fixedSize: const Size(36, 36),
      ),
      icon: Icon(icon, size: 22),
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: selected
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  height: 1.2,
                ),
          ),
        ),
      ),
    );
  }
}
