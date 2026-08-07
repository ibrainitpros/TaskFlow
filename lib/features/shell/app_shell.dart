import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/nav_items.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../export/share_flowchart.dart';
import '../flowchart/flowchart_view.dart';
import '../list/task_list_view.dart';
import '../task_editor/project_context.dart';
import '../task_editor/task_editor_sheet.dart';
import 'app_sidebar.dart';
import 'new_project_dialog.dart';
import 'shell_header.dart';
import 'shell_state.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  static const double sidebarWidth = 260;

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shell = ref.watch(shellProvider);
    final ready = ref.watch(databaseReadyProvider);
    ref.watch(remindersReadyProvider);
    ref.watch(locationMonitorReadyProvider);
    final projects = ref.watch(projectsProvider).value ?? const [];
    final tags = ref.watch(tagsProvider).value ?? const [];
    final counts = ref.watch(navCountsProvider).value ?? const NavCounts();

    final smartLists = ShellNav.smartListsWithCounts(counts);
    final projectItems = ShellNav.projectsFrom(projects, counts);
    final overview = ShellNav.overviewWithCounts(counts);
    final tagItems = ShellNav.tagsFrom(tags, counts);

    final navItem = ShellNav.findById(
      shell.selectedNavId,
      projects: projects,
      tags: tags,
      counts: counts,
    );
    final isWide = MediaQuery.sizeOf(context).width >= 700;

    final sidebar = AppSidebar(
      selectedId: shell.selectedNavId,
      smartLists: smartLists,
      projects: projectItems,
      overview: overview,
      tags: tagItems,
      onSelect: (id) {
        ref.read(shellProvider.notifier).selectNav(id);
      },
      onNewProject: () => _createProject(context, ref),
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
          onViewModeChanged: (mode) {
            ref.read(shellProvider.notifier).setViewMode(mode);
          },
          onShowCompletedChanged: (value) {
            ref.read(shellProvider.notifier).toggleShowCompleted(value);
          },
          onAddPressed: () => _openCreate(context, ref),
          onSharePressed: shareAction,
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
                style: const TextStyle(color: AppColors.textSecondary),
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
      return Scaffold(
        body: Row(
          children: [
            SizedBox(width: sidebarWidth, child: sidebar),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      drawer: Drawer(
        width: sidebarWidth,
        backgroundColor: Colors.transparent,
        child: AppSidebar(
          selectedId: shell.selectedNavId,
          smartLists: smartLists,
          projects: projectItems,
          overview: overview,
          tags: tagItems,
          onSelect: (id) {
            ref.read(shellProvider.notifier).selectNav(id);
            Navigator.of(context).pop();
          },
          onNewProject: () {
            Navigator.of(context).pop();
            _createProject(context, ref);
          },
        ),
      ),
      appBar: AppBar(
        title: Text(navItem.label),
        actions: [
          if (shareAction != null)
            IconButton(
              onPressed: shareAction,
              tooltip: 'Share flowchart',
              icon: const Icon(Icons.ios_share_outlined),
            ),
          IconButton(
            onPressed: () => _openCreate(context, ref),
            tooltip: 'Add task',
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: body,
    );
  }
}
