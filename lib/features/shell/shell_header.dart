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
    this.onCalculatorPressed,
    this.vaultRevealed = false,
    this.onSharePressed,
    this.onShareProjectPressed,
    this.onToggleSidebar,
    this.sidebarVisible = true,
    this.compact = false,
    this.isTemplateContext = false,
    this.onSaveAsTemplate,
    this.onDeployTemplate,
  });

  final NavItem navItem;
  final ContentViewMode viewMode;
  final bool showCompleted;
  final ValueChanged<ContentViewMode> onViewModeChanged;
  final ValueChanged<bool> onShowCompletedChanged;
  final VoidCallback onAddPressed;
  final VoidCallback? onCalculatorPressed;

  /// Vault unlocked — protected projects visible; calc icon shows filled.
  final bool vaultRevealed;

  final VoidCallback? onSharePressed;

  /// Collaborate / invite teammates (distinct from flowchart PDF share).
  final VoidCallback? onShareProjectPressed;

  /// Wide layout only: show/hide the lateral menu.
  final VoidCallback? onToggleSidebar;
  final bool sidebarVisible;

  /// Narrow layout: title / share / add live in the [AppBar] instead.
  final bool compact;

  /// True when viewing a template (hides completion toggle, shows deploy).
  final bool isTemplateContext;

  /// Shown when viewing a regular project.
  final VoidCallback? onSaveAsTemplate;

  /// Shown when viewing a template.
  final VoidCallback? onDeployTemplate;

  /// Below this content width, stack title/actions above the view controls
  /// so the header does not overflow (common with sidebar + foldables).
  static const double _stackedBreakpoint = 580;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 16,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border(
          bottom: BorderSide(color: colors.divider, width: 0.5),
        ),
      ),
      child: compact ? _buildCompact(context) : _buildWide(context),
    );
  }

  Widget _buildCompact(BuildContext context) {
    final colors = context.colors;
    // Scale down rather than overflow on narrow cover screens / large text.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ViewModeToggle(
            viewMode: viewMode,
            onChanged: onViewModeChanged,
          ),
          const SizedBox(width: 8),
          if (!isTemplateContext)
            Tooltip(
              message: 'Show completed',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Completed',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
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
          if (isTemplateContext && onDeployTemplate != null)
            TextButton.icon(
              onPressed: onDeployTemplate,
              icon: const Icon(Icons.rocket_launch_outlined, size: 18),
              label: const Text('Deploy'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accent,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
            ),
          if (!isTemplateContext && onSaveAsTemplate != null)
            _HeaderIconButton(
              onPressed: onSaveAsTemplate!,
              tooltip: 'Save as Template',
              icon: Icons.dashboard_customize_outlined,
            ),
        ],
      ),
    );
  }

  Widget _buildWide(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < _stackedBreakpoint) {
          return _buildStacked(context);
        }
        return _buildSingleRow(context);
      },
    );
  }

  Widget? _menuButton() {
    if (onToggleSidebar == null) return null;
    return _HeaderIconButton(
      onPressed: onToggleSidebar!,
      tooltip: sidebarVisible ? 'Hide menu' : 'Show menu',
      icon: sidebarVisible ? Icons.menu_open : Icons.menu,
    );
  }

  Widget _buildSingleRow(BuildContext context) {
    final colors = context.colors;
    final menu = _menuButton();
    return Row(
      children: [
        if (menu != null) ...[
          menu,
          const SizedBox(width: 4),
        ],
        Expanded(child: _Title(navItem: navItem)),
        _ViewModeToggle(
          viewMode: viewMode,
          onChanged: onViewModeChanged,
        ),
        const SizedBox(width: 12),
        if (!isTemplateContext) ...[
          Text(
            'Show Completed',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                  height: 1.2,
                ),
          ),
          const SizedBox(width: 6),
          CupertinoSwitch(
            value: showCompleted,
            activeTrackColor: AppColors.accent,
            onChanged: onShowCompletedChanged,
          ),
        ],
        if (isTemplateContext && onDeployTemplate != null)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: TextButton.icon(
              onPressed: onDeployTemplate,
              icon: const Icon(Icons.rocket_launch_outlined, size: 18),
              label: const Text('Deploy'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accent,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
            ),
          ),
        if (!isTemplateContext && onSaveAsTemplate != null)
          _HeaderIconButton(
            onPressed: onSaveAsTemplate!,
            tooltip: 'Save as Template',
            icon: Icons.dashboard_customize_outlined,
          ),
        if (onShareProjectPressed != null)
          _HeaderIconButton(
            onPressed: onShareProjectPressed!,
            tooltip: 'Share project',
            icon: Icons.group_add_outlined,
          ),
        if (onSharePressed != null)
          _HeaderIconButton(
            onPressed: onSharePressed!,
            tooltip: 'Share flowchart',
            icon: Icons.ios_share_outlined,
          ),
        if (onCalculatorPressed != null)
          _HeaderIconButton(
            onPressed: onCalculatorPressed!,
            tooltip: vaultRevealed ? 'Hide protected projects' : 'Calculator',
            icon: vaultRevealed ? Icons.calculate : Icons.calculate_outlined,
            highlighted: vaultRevealed,
          ),
        _HeaderIconButton(
          onPressed: onAddPressed,
          tooltip: 'Add task',
          icon: Icons.add,
        ),
      ],
    );
  }

  Widget _buildStacked(BuildContext context) {
    final colors = context.colors;
    final menu = _menuButton();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (menu != null) ...[
              menu,
              const SizedBox(width: 4),
            ],
            Expanded(child: _Title(navItem: navItem)),
            if (onShareProjectPressed != null)
              _HeaderIconButton(
                onPressed: onShareProjectPressed!,
                tooltip: 'Share project',
                icon: Icons.group_add_outlined,
              ),
            if (onSharePressed != null)
              _HeaderIconButton(
                onPressed: onSharePressed!,
                tooltip: 'Share flowchart',
                icon: Icons.ios_share_outlined,
              ),
            if (onCalculatorPressed != null)
              _HeaderIconButton(
                onPressed: onCalculatorPressed!,
                tooltip:
                    vaultRevealed ? 'Hide protected projects' : 'Calculator',
                icon: vaultRevealed ? Icons.calculate : Icons.calculate_outlined,
                highlighted: vaultRevealed,
              ),
            _HeaderIconButton(
              onPressed: onAddPressed,
              tooltip: 'Add task',
              icon: Icons.add,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Flexible(
              child: _ViewModeToggle(
                viewMode: viewMode,
                onChanged: onViewModeChanged,
              ),
            ),
            if (!isTemplateContext) ...[
              const SizedBox(width: 8),
              Text(
                'Show Completed',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                      height: 1.2,
                    ),
              ),
              const SizedBox(width: 6),
              CupertinoSwitch(
                value: showCompleted,
                activeTrackColor: AppColors.accent,
                onChanged: onShowCompletedChanged,
              ),
            ],
            if (isTemplateContext && onDeployTemplate != null) ...[
              const Spacer(),
              TextButton.icon(
                onPressed: onDeployTemplate,
                icon: const Icon(Icons.rocket_launch_outlined, size: 18),
                label: const Text('Deploy'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
              ),
            ],
            if (!isTemplateContext && onSaveAsTemplate != null) ...[
              const Spacer(),
              _HeaderIconButton(
                onPressed: onSaveAsTemplate!,
                tooltip: 'Save as Template',
                icon: Icons.dashboard_customize_outlined,
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.navItem});

  final NavItem navItem;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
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
              color: colors.textPrimary,
            ),
          ),
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  navItem.label,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                ),
              ),
              if (navItem.showVaultLock) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.lock_outline,
                  size: 16,
                  color: colors.textSecondary,
                ),
              ],
            ],
          ),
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
    this.highlighted = false,
  });

  final VoidCallback onPressed;
  final String tooltip;
  final IconData icon;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      style: IconButton.styleFrom(
        foregroundColor:
            highlighted ? AppColors.accent : colors.textPrimary,
        backgroundColor: highlighted
            ? AppColors.accent.withValues(alpha: 0.18)
            : Colors.transparent,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.all(6),
        minimumSize: const Size(36, 36),
        fixedSize: const Size(36, 36),
      ),
      icon: Icon(icon, size: 22, fill: highlighted ? 1 : 0),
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
        color: context.colors.canvas,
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
    final colors = context.colors;
    return Material(
      color: selected ? colors.background : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      elevation: selected ? 0.5 : 0,
      shadowColor: colors.cardShadow,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: selected ? colors.textPrimary : colors.textSecondary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  height: 1.2,
                ),
          ),
        ),
      ),
    );
  }
}
