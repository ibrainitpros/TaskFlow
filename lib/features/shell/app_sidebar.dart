import 'package:flutter/material.dart';

import '../../core/constants/nav_items.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/app_version_label.dart';
import '../settings/appearance_settings.dart';
import '../settings/magic_todo_settings.dart';
import 'sidebar_search.dart';

class AppSidebar extends StatelessWidget {
  const AppSidebar({
    super.key,
    required this.selectedId,
    required this.onSelect,
    required this.onNewProject,
    required this.onDeleteProject,
    this.onToggleProjectHidden,
    this.onShareProject,
    required this.onNewTemplate,
    required this.onDeleteTemplate,
    required this.onDeployTemplate,
    required this.onNewTag,
    required this.onEditTag,
    required this.smartLists,
    required this.projects,
    required this.templates,
    required this.overview,
    required this.tags,
    this.accountEmail,
    this.onSignOut,
    this.onSearchResultSelected,
    this.onCollapse,
  });

  final String selectedId;
  final ValueChanged<String> onSelect;
  final VoidCallback onNewProject;
  final ValueChanged<NavItem> onDeleteProject;
  final ValueChanged<NavItem>? onToggleProjectHidden;
  final ValueChanged<NavItem>? onShareProject;
  final VoidCallback onNewTemplate;
  final ValueChanged<NavItem> onDeleteTemplate;
  final ValueChanged<NavItem> onDeployTemplate;
  final VoidCallback onNewTag;
  final ValueChanged<NavItem> onEditTag;
  final List<NavItem> smartLists;
  final List<NavItem> projects;
  final List<NavItem> templates;
  final List<NavItem> overview;
  final List<NavItem> tags;
  final String? accountEmail;
  final VoidCallback? onSignOut;
  final VoidCallback? onSearchResultSelected;

  /// Wide layout: collapses the docked lateral menu.
  final VoidCallback? onCollapse;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return ColoredBox(
      color: colors.sidebar,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: AppLogo(
                        size: 28,
                        showWordmark: true,
                        spacing: 10,
                        wordmarkStyle:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colors.textPrimary,
                                ),
                      ),
                    ),
                  ),
                  if (onCollapse != null)
                    IconButton(
                      onPressed: onCollapse,
                      tooltip: 'Hide menu',
                      visualDensity: VisualDensity.compact,
                      style: IconButton.styleFrom(
                        foregroundColor: colors.textSecondary,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        minimumSize: const Size(36, 36),
                      ),
                      icon: const Icon(Icons.chevron_left, size: 22),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: SidebarSearch(
                onResultSelected: onSearchResultSelected,
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                children: [
                  ...smartLists.map(
                    (item) => _NavTile(
                      item: item,
                      selected: item.id == selectedId,
                      onTap: () => onSelect(item.id),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const _SectionLabel('Projects'),
                  ...projects.map(
                    (item) => _NavTile(
                      item: item,
                      selected: item.id == selectedId,
                      onTap: () => onSelect(item.id),
                      onRequestDelete: item.isOwned
                          ? () => onDeleteProject(item)
                          : null,
                      onRequestHide: onToggleProjectHidden == null
                          ? null
                          : () => onToggleProjectHidden!(item),
                      onRequestShare: onShareProject == null
                          ? null
                          : () => onShareProject!(item),
                    ),
                  ),
                  _SidebarActionButton(
                    label: 'New Project',
                    onTap: onNewProject,
                  ),
                  const SizedBox(height: 12),
                  const _SectionLabel('Templates'),
                  ...templates.map(
                    (item) => _NavTile(
                      item: item,
                      selected: item.id == selectedId,
                      onTap: () => onSelect(item.id),
                      onRequestDelete: () => onDeleteTemplate(item),
                      onRequestDeploy: () => onDeployTemplate(item),
                    ),
                  ),
                  _SidebarActionButton(
                    label: 'New Template',
                    onTap: onNewTemplate,
                  ),
                  const SizedBox(height: 12),
                  const _SectionLabel('Overview'),
                  ...overview.map(
                    (item) => _NavTile(
                      item: item,
                      selected: item.id == selectedId,
                      onTap: () => onSelect(item.id),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const _SectionLabel('Tags'),
                  ...tags.map(
                    (item) => _NavTile(
                      item: item,
                      selected: item.id == selectedId,
                      onTap: () => onSelect(item.id),
                      onRequestDelete: () => onEditTag(item),
                    ),
                  ),
                  _SidebarActionButton(
                    label: 'New Tag',
                    onTap: onNewTag,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Divider(color: colors.divider, height: 1),
                  const SizedBox(height: 12),
                  const AppearanceSettings(),
                  const SizedBox(height: 12),
                  const MagicTodoSettings(),
                  if (accountEmail != null || onSignOut != null) ...[
                    const SizedBox(height: 12),
                    Divider(color: colors.divider, height: 1),
                    const SizedBox(height: 10),
                    if (accountEmail != null)
                      Text(
                        accountEmail!,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                      ),
                    if (onSignOut != null)
                      Row(
                        children: [
                          TextButton(
                            onPressed: onSignOut,
                            style: TextButton.styleFrom(
                              alignment: Alignment.centerLeft,
                              foregroundColor: AppColors.accent,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                            ),
                            child: const Text('Sign out'),
                          ),
                          const Spacer(),
                          const AppVersionLabel(),
                        ],
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      child: Text(
        label.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.textSecondary,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.item,
    required this.selected,
    required this.onTap,
    this.onRequestDelete,
    this.onRequestHide,
    this.onRequestDeploy,
    this.onRequestShare,
  });

  final NavItem item;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onRequestDelete;
  final VoidCallback? onRequestHide;
  final VoidCallback? onRequestDeploy;
  final VoidCallback? onRequestShare;

  Future<void> _handleLongPress(BuildContext context) async {
    if (onRequestDeploy != null) {
      final action = await showModalBottomSheet<String>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.rocket_launch_outlined),
                title: const Text('Deploy as Project'),
                onTap: () => Navigator.pop(context, 'deploy'),
              ),
              ListTile(
                leading: Icon(Icons.delete_outline, color: context.colors.textSecondary),
                title: const Text('Delete Template'),
                onTap: () => Navigator.pop(context, 'delete'),
              ),
            ],
          ),
        ),
      );
      if (action == 'deploy') onRequestDeploy!();
      if (action == 'delete') onRequestDelete?.call();
      return;
    }

    if (onRequestShare != null || onRequestHide != null || onRequestDelete != null) {
      final action = await showModalBottomSheet<String>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (onRequestShare != null)
                ListTile(
                  leading: const Icon(Icons.group_add_outlined),
                  title: Text(item.isOwned ? 'Share project' : 'View team'),
                  onTap: () => Navigator.pop(context, 'share'),
                ),
              if (onRequestHide != null)
                ListTile(
                  leading: const Icon(Icons.visibility_off_outlined),
                  title: const Text('Hide in vault'),
                  onTap: () => Navigator.pop(context, 'hide'),
                ),
              if (onRequestDelete != null)
                ListTile(
                  leading: Icon(Icons.delete_outline, color: context.colors.textSecondary),
                  title: const Text('Delete project'),
                  onTap: () => Navigator.pop(context, 'delete'),
                ),
            ],
          ),
        ),
      );
      if (action == 'share') onRequestShare?.call();
      if (action == 'hide') onRequestHide?.call();
      if (action == 'delete') onRequestDelete?.call();
      return;
    }

    onRequestDelete?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg =
        selected ? AppColors.sidebarSelectedText : colors.textPrimary;
    final muted = selected
        ? AppColors.sidebarSelectedText.withValues(alpha: 0.85)
        : colors.textSecondary;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: selected ? AppColors.sidebarSelected : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          onLongPress: () => _handleLongPress(context),
          onSecondaryTap: () => _handleLongPress(context),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                SizedBox(width: 8 + item.depth * 16),
                if (item.tagColor != null)
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(
                      color: item.tagColor,
                      shape: BoxShape.circle,
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(
                      item.isSubProject
                          ? Icons.subdirectory_arrow_right
                          : item.icon,
                      size: item.isSubProject ? 16 : 18,
                      color: fg,
                    ),
                  ),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.label,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: fg,
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                        ),
                      ),
                      if (item.isShared) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.group_outlined,
                          size: 14,
                          color: muted,
                        ),
                      ],
                      if (item.showVaultLock) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.lock_outline,
                          size: 14,
                          color: muted,
                        ),
                      ],
                    ],
                  ),
                ),
                if (item.count != null)
                  Text(
                    '${item.count}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: muted,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarActionButton extends StatelessWidget {
  const _SidebarActionButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.add, size: 18, color: colors.textSecondary),
              const SizedBox(width: 8),
              Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
