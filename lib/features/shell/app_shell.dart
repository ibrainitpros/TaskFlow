import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/nav_items.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../features/auth/auth_providers.dart';
import '../export/share_flowchart.dart';
import '../flowchart/flowchart_view.dart';
import '../list/task_list_view.dart';
import '../task_editor/project_context.dart';
import '../task_editor/task_editor_sheet.dart';
import '../vault/calculator_unlock_sheet.dart';
import '../vault/vault_providers.dart';
import '../vault/vault_visibility.dart';
import 'app_sidebar.dart';
import 'delete_project_dialog.dart';
import 'delete_tag_dialog.dart';
import 'deploy_template_dialog.dart';
import 'new_project_dialog.dart';
import 'new_template_dialog.dart';
import 'save_template_dialog.dart';
import 'share_project_dialog.dart';
import 'shell_header.dart';
import 'shell_state.dart';
import 'tag_editor_dialog.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  static const double sidebarWidth = 260;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(refreshFromCloudProvider)();
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      ref.read(vaultControllerProvider).concealAndRedirect();
    }
  }

  void _openCalculator(BuildContext context) {
    final controller = ref.read(vaultControllerProvider);
    if (controller.handleCalculatorTap()) {
      return;
    }

    CalculatorUnlockSheet.show(
      context,
      onEquals: (result) async {
        final outcome =
            await ref.read(vaultControllerProvider).handleMainEquals(
                  vaultPin: result.vaultPin,
                  changeFromPin: result.changeFromPin,
                  changeToPin: result.changeToPin,
                );
        if (context.mounted && outcome.snackbarMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(outcome.snackbarMessage!)),
          );
        }
        return outcome.closeSheet;
      },
    );
  }

  NavItem _navItemWithVaultLock(
    NavItem item,
    List<Project> projects,
    bool vaultRevealed,
  ) {
    if (!vaultRevealed || item.section != NavSection.projects) return item;
    final protected = projects.any((p) => p.id == item.id && p.isHidden);
    if (!protected) return item;
    return NavItem(
      id: item.id,
      label: item.label,
      section: item.section,
      icon: item.icon,
      count: item.count,
      tagColor: item.tagColor,
      showVaultLock: true,
    );
  }

  Future<void> _toggleProjectHidden(
    BuildContext context,
    WidgetRef ref,
    String projectId,
  ) async {
    final projects = ref.read(projectsProvider).value ?? const [];
    final matches = projects.where((p) => p.id == projectId);
    if (matches.isEmpty) return;
    final project = matches.first;
    final visibility = ref.read(vaultVisibilityProvider);
    if (project.isHidden) {
      await visibility.unprotectProject(projectId);
    } else {
      await visibility.hideProject(project);
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          project.isHidden ? 'Project unprotected' : 'Project hidden',
        ),
      ),
    );
  }


  void _openCreate(BuildContext context, WidgetRef ref) {
    final shell = ref.read(shellProvider);
    final projects = ref.read(projectsProvider).value ?? const [];
    showTaskEditor(
      context,
      preferredProjectId: preferredProjectId(
        navId: shell.selectedNavId,
        projects: projects,
      ),
    );
  }

  Future<void> _createProject(BuildContext context, WidgetRef ref) async {
    final name = await showNewProjectDialog(context);
    if (name == null || !context.mounted) return;
    final project =
        await ref.read(projectActionsProvider).createProject(name: name);
    if (!context.mounted) return;
    ref.read(shellProvider.notifier).selectNav(project.id);
  }

  Future<void> _createTemplate(BuildContext context, WidgetRef ref) async {
    final name = await showNewTemplateDialog(context);
    if (name == null || !context.mounted) return;
    final template =
        await ref.read(projectActionsProvider).createTemplate(name: name);
    if (!context.mounted) return;
    ref.read(shellProvider.notifier).selectNav(template.id);
  }

  Future<void> _saveAsTemplate(
    BuildContext context,
    WidgetRef ref,
    Project project,
  ) async {
    final name = await showSaveTemplateDialog(
      context,
      defaultName: '${project.name} Template',
    );
    if (name == null || !context.mounted) return;
    final template = await ref
        .read(projectActionsProvider)
        .saveProjectAsTemplate(project.id, name: name);
    if (!context.mounted) return;
    ref.read(shellProvider.notifier).selectNav(template.id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Saved template "$name"')),
    );
  }

  Future<void> _deployTemplate(
    BuildContext context,
    WidgetRef ref,
    NavItem templateItem,
  ) async {
    final name = await showDeployTemplateDialog(
      context,
      defaultName: templateItem.label,
    );
    if (name == null || !context.mounted) return;
    final project = await ref
        .read(projectActionsProvider)
        .deployTemplate(templateItem.id, name: name);
    if (!context.mounted) return;
    ref.read(shellProvider.notifier).selectNav(project.id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Deployed project "$name"')),
    );
  }

  Future<void> _deleteProject(
    BuildContext context,
    WidgetRef ref,
    NavItem project,
  ) async {
    final confirmed = await confirmDeleteProject(
      context,
      projectName: project.label,
      taskCount: project.count ?? 0,
    );
    if (!confirmed || !context.mounted) return;

    final wasSelected =
        ref.read(shellProvider).selectedNavId == project.id;
    await ref.read(projectActionsProvider).deleteProject(project.id);
    if (!context.mounted) return;
    if (wasSelected) {
      ref.read(shellProvider.notifier).selectNav('actual');
    }
  }

  Future<void> _createTag(BuildContext context, WidgetRef ref) async {
    final result = await showCreateTagDialog(context);
    if (result == null || result.delete || !context.mounted) return;
    final tag = await ref.read(tagActionsProvider).createTag(
          name: result.name,
          colorValue: result.colorValue,
        );
    if (!context.mounted) return;
    ref.read(shellProvider.notifier).selectNav(tag.id);
  }

  Future<void> _editTag(
    BuildContext context,
    WidgetRef ref,
    NavItem tagItem,
  ) async {
    final tags = ref.read(tagsProvider).value ?? const [];
    final matches = tags.where((t) => t.id == tagItem.id);
    if (matches.isEmpty) return;
    final tag = matches.first;

    final result = await showEditTagDialog(context, tag: tag);
    if (result == null || !context.mounted) return;

    if (result.delete) {
      final confirmed = await confirmDeleteTag(
        context,
        tagName: tag.name,
        taskCount: tagItem.count ?? 0,
      );
      if (!confirmed || !context.mounted) return;
      final wasSelected =
          ref.read(shellProvider).selectedNavId == tag.id;
      await ref.read(tagActionsProvider).deleteTag(tag.id);
      if (!context.mounted) return;
      if (wasSelected) {
        ref.read(shellProvider.notifier).selectNav('actual');
      }
      return;
    }

    await ref.read(tagActionsProvider).updateTag(
          Tag(
            id: tag.id,
            name: result.name,
            colorValue: result.colorValue,
            sortOrder: tag.sortOrder,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final shell = ref.watch(shellProvider);
    final ready = ref.watch(databaseReadyProvider);
    ref.watch(remindersReadyProvider);
    ref.watch(locationMonitorReadyProvider);
    final projectsAsync = ref.watch(uiProjectsProvider);
    final projects = projectsAsync.value ?? const [];
    final regularProjects =
        projects.where((p) => !p.isTemplate).toList();
    final templateProjects =
        projects.where((p) => p.isTemplate).toList();
    final tags = ref.watch(tagsProvider).value ?? const [];
    final counts = ref.watch(navCountsProvider).value ?? const NavCounts();
    final accountEmail = ref.watch(authUserProvider)?.email;
    final currentUserId = ref.watch(authUserProvider)?.id;
    final sharedProjectIds =
        ref.watch(sharedProjectIdsProvider).value ?? const <String>{};
    final vaultRevealed = ref.watch(vaultRevealedProvider);
    final isTemplateContext = ref.watch(isTemplateContextProvider);
    final selectedProject = ref.watch(selectedProjectProvider);
    Future<void> signOut() => ref.read(signOutProvider)();

    final smartLists = ShellNav.smartListsWithCounts(counts);
    final projectItems = ShellNav.projectsFrom(
      regularProjects,
      counts,
      showVaultLocks: vaultRevealed,
      currentUserId: currentUserId,
      sharedProjectIds: sharedProjectIds,
    );
    final templateItems = ShellNav.templatesFrom(templateProjects, counts);
    final overview = ShellNav.overviewWithCounts(counts);
    final tagItems = ShellNav.tagsFrom(tags, counts);

    final navItem = _navItemWithVaultLock(
      ShellNav.findById(
        shell.selectedNavId,
        projects: regularProjects,
        templates: templateProjects,
        tags: tags,
        counts: counts,
      ),
      projects,
      vaultRevealed,
    );
    final isWide = MediaQuery.sizeOf(context).width >= 700;

    final sidebar = AppSidebar(
      selectedId: shell.selectedNavId,
      smartLists: smartLists,
      projects: projectItems,
      templates: templateItems,
      overview: overview,
      tags: tagItems,
      accountEmail: accountEmail,
      onSignOut: signOut,
      onSelect: (id) {
        ref.read(shellProvider.notifier).selectNav(id);
      },
      onNewProject: () => _createProject(context, ref),
      onDeleteProject: (item) => _deleteProject(context, ref, item),
      onToggleProjectHidden: vaultRevealed
          ? (item) => _toggleProjectHidden(context, ref, item.id)
          : null,
      onShareProject: (item) {
        Project? project;
        for (final p in regularProjects) {
          if (p.id == item.id) {
            project = p;
            break;
          }
        }
        if (project == null || project.isTemplate || project.isHidden) return;
        showShareProjectDialog(context, project: project);
      },
      onNewTemplate: () => _createTemplate(context, ref),
      onDeleteTemplate: (item) => _deleteProject(context, ref, item),
      onDeployTemplate: (item) => _deployTemplate(context, ref, item),
      onNewTag: () => _createTag(context, ref),
      onEditTag: (item) => _editTag(context, ref, item),
      onCollapse: isWide
          ? () => ref.read(shellProvider.notifier).setSidebarVisible(false)
          : null,
    );

    final shareAction = shell.viewMode == ContentViewMode.flowchart
        ? () => shareCurrentFlowchart(context, ref)
        : null;

    final body = Column(
      children: [
        ShellHeader(
          navItem: navItem,
          viewMode: shell.viewMode,
          showCompleted: shell.showCompleted,
          compact: !isWide,
          sidebarVisible: shell.sidebarVisible,
          onToggleSidebar: isWide
              ? () => ref.read(shellProvider.notifier).toggleSidebar()
              : null,
          onViewModeChanged: (mode) {
            ref.read(shellProvider.notifier).setViewMode(mode);
          },
          onShowCompletedChanged: (value) {
            ref.read(shellProvider.notifier).toggleShowCompleted(value);
          },
          onAddPressed: () => _openCreate(context, ref),
          onCalculatorPressed: () => _openCalculator(context),
          vaultRevealed: vaultRevealed,
          onSharePressed: shareAction,
          onShareProjectPressed: selectedProject != null &&
                  !selectedProject.isTemplate &&
                  !selectedProject.isHidden
              ? () => showShareProjectDialog(context, project: selectedProject)
              : null,
          isTemplateContext: isTemplateContext,
          onSaveAsTemplate: selectedProject != null && !selectedProject.isTemplate
              ? () => _saveAsTemplate(context, ref, selectedProject)
              : null,
          onDeployTemplate: isTemplateContext && selectedProject != null
              ? () => _deployTemplate(
                    context,
                    ref,
                    NavItem(
                      id: selectedProject.id,
                      label: selectedProject.name,
                      section: NavSection.templates,
                      icon: Icons.dashboard_customize_outlined,
                    ),
                  )
              : null,
        ),
        Expanded(
          child: ready.when(
            loading: () => const Center(
              child: CircularProgressIndicator(color: AppColors.accent),
            ),
            error: (error, _) => Center(
              child: Text(
                'Failed to open database:\n$error',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.colors.textSecondary),
              ),
            ),
            data: (_) => shell.viewMode == ContentViewMode.flowchart
                ? const FlowchartView()
                : const TaskListView(),
          ),
        ),
      ],
    );

    if (isWide) {
      // No AppBar in wide mode — SafeArea keeps the header below the status
      // bar / cutouts (critical on foldables and edge-to-edge Android).
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              ClipRect(
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeInOut,
                  alignment: Alignment.centerLeft,
                  widthFactor: shell.sidebarVisible ? 1 : 0,
                  child: SizedBox(
                    width: AppShell.sidebarWidth,
                    child: sidebar,
                  ),
                ),
              ),
              Expanded(child: body),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      drawer: Drawer(
        width: AppShell.sidebarWidth,
        backgroundColor: Colors.transparent,
        child: AppSidebar(
          selectedId: shell.selectedNavId,
          smartLists: smartLists,
          projects: projectItems,
          templates: templateItems,
          overview: overview,
          tags: tagItems,
          accountEmail: accountEmail,
          onSignOut: signOut,
          onSelect: (id) {
            ref.read(shellProvider.notifier).selectNav(id);
            Navigator.of(context).pop();
          },
          onSearchResultSelected: () {
            Navigator.of(context).pop();
          },
          onNewProject: () {
            Navigator.of(context).pop();
            _createProject(context, ref);
          },
          onDeleteProject: (item) async {
            Navigator.of(context).pop();
            await _deleteProject(context, ref, item);
          },
          onToggleProjectHidden: vaultRevealed
              ? (item) async {
                  Navigator.of(context).pop();
                  await _toggleProjectHidden(context, ref, item.id);
                }
              : null,
          onShareProject: (item) async {
            Navigator.of(context).pop();
            Project? project;
            for (final p in regularProjects) {
              if (p.id == item.id) {
                project = p;
                break;
              }
            }
            if (project == null || project.isTemplate || project.isHidden) {
              return;
            }
            await showShareProjectDialog(context, project: project);
          },
          onNewTemplate: () {
            Navigator.of(context).pop();
            _createTemplate(context, ref);
          },
          onDeleteTemplate: (item) async {
            Navigator.of(context).pop();
            await _deleteProject(context, ref, item);
          },
          onDeployTemplate: (item) async {
            Navigator.of(context).pop();
            await _deployTemplate(context, ref, item);
          },
          onNewTag: () {
            Navigator.of(context).pop();
            _createTag(context, ref);
          },
          onEditTag: (item) async {
            Navigator.of(context).pop();
            await _editTag(context, ref, item);
          },
        ),
      ),
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                navItem.label,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (navItem.showVaultLock) ...[
              const SizedBox(width: 8),
              Icon(
                Icons.lock_outline,
                size: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ],
          ],
        ),
        actions: [
          if (selectedProject != null && !selectedProject.isTemplate)
            IconButton(
              onPressed: () => _saveAsTemplate(context, ref, selectedProject),
              tooltip: 'Save as Template',
              icon: const Icon(Icons.dashboard_customize_outlined),
            ),
          if (isTemplateContext && selectedProject != null)
            IconButton(
              onPressed: () => _deployTemplate(
                    context,
                    ref,
                    NavItem(
                      id: selectedProject.id,
                      label: selectedProject.name,
                      section: NavSection.templates,
                      icon: Icons.dashboard_customize_outlined,
                    ),
                  ),
              tooltip: 'Deploy template',
              icon: const Icon(Icons.rocket_launch_outlined),
            ),
          if (shareAction != null)
            IconButton(
              onPressed: shareAction,
              tooltip: 'Share flowchart',
              icon: const Icon(Icons.ios_share_outlined),
            ),
          IconButton(
            onPressed: () => _openCalculator(context),
            tooltip:
                vaultRevealed ? 'Hide protected projects' : 'Calculator',
            style: vaultRevealed
                ? IconButton.styleFrom(
                    foregroundColor: AppColors.accent,
                    backgroundColor:
                        AppColors.accent.withValues(alpha: 0.18),
                  )
                : null,
            icon: Icon(
              vaultRevealed ? Icons.calculate : Icons.calculate_outlined,
              fill: vaultRevealed ? 1 : 0,
            ),
          ),
          IconButton(
            onPressed: () => _openCreate(context, ref),
            tooltip: 'Add task',
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: body,
      ),
    );
  }
}
