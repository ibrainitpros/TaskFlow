import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/completion_messages.dart';
import '../../data/providers.dart';
import '../../data/task_filters.dart';
import '../../features/auth/auth_providers.dart';
import '../../features/shell/shell_state.dart';
import '../task_editor/task_editor_sheet.dart';
import 'task_group_header.dart';
import 'task_row.dart';

class TaskListView extends ConsumerWidget {
  const TaskListView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shell = ref.watch(shellProvider);
    final tasksAsync = ref.watch(uiTasksProvider);
    final projectsAsync = ref.watch(uiProjectsProvider);
    final tagsAsync = ref.watch(tagsProvider);
    final depsAsync = ref.watch(dependenciesProvider);
    final blocked = ref.watch(blockedTaskIdsProvider);
    final gateTaskIds = ref.watch(gateTaskIdsProvider);
    final templateProjectIds = ref.watch(templateProjectIdsProvider);
    final completionEnabled = !ref.watch(isTemplateContextProvider);

    return tasksAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      ),
      error: (error, _) => Center(
        child: Text(
          'Could not load tasks:\n$error',
          textAlign: TextAlign.center,
          style: TextStyle(color: context.colors.textSecondary),
        ),
      ),
      data: (tasks) {
        final colors = context.colors;
        final projects = projectsAsync.value ?? const [];
        final tags = tagsAsync.value ?? const [];
        final deps = depsAsync.value ?? const [];
        final projectIds = {for (final p in projects) p.id};
        final tagIds = {for (final t in tags) t.id};
        final tagsById = {for (final t in tags) t.id: t};

        final filtered = TaskFilters.forNav(
          navId: shell.selectedNavId,
          tasks: tasks,
          blockedIds: blocked,
          projectIds: projectIds,
          tagIds: tagIds,
          showCompleted: shell.showCompleted,
          templateProjectIds: templateProjectIds,
          dependencies: deps,
        );
        final groups = TaskFilters.groupByProject(
          tasks: filtered,
          projects: projects,
          dependencies: deps,
          blockedIds: blocked,
        );

        if (groups.isEmpty) {
          return ColoredBox(
            color: colors.background,
            child: Center(
              child: Text(
                'No tasks in this list',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: colors.textSecondary,
                    ),
              ),
            ),
          );
        }

        return ColoredBox(
          color: colors.background,
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 32),
            itemCount: groups.length,
            itemBuilder: (context, index) {
              final group = groups[index];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TaskGroupHeader(
                    title: group.project.name,
                    taskCount: group.tasks.length,
                  ),
                  TaskLinkedGroup(
                    tasks: group.tasks,
                    dependencies: deps,
                    tagsById: tagsById,
                    blockedIds: blocked,
                    gateTaskIds: gateTaskIds,
                    completionEnabled: completionEnabled,
                    currentUserId: ref.watch(authUserProvider)?.id,
                    onToggleCompleted: (task, value) async {
                      final ok = await ref
                          .read(taskActionsProvider)
                          .setCompleted(task.id, value);
                      if (!context.mounted || ok) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            completionBlockedMessage(
                              task: task,
                              currentUserId: ref.read(authUserProvider)?.id,
                              gateTaskIds: gateTaskIds,
                            ),
                          ),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                    onOpen: (task) {
                      showTaskEditor(context, task: task);
                    },
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
