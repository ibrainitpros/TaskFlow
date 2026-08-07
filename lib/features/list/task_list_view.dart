import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/providers.dart';
import '../../data/task_filters.dart';
import '../../features/shell/shell_state.dart';
import '../task_editor/task_editor_sheet.dart';
import 'task_group_header.dart';
import 'task_row.dart';

class TaskListView extends ConsumerWidget {
  const TaskListView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shell = ref.watch(shellProvider);
    final tasksAsync = ref.watch(tasksProvider);
    final projectsAsync = ref.watch(projectsProvider);
    final tagsAsync = ref.watch(tagsProvider);
    final depsAsync = ref.watch(dependenciesProvider);
    final blocked = ref.watch(blockedTaskIdsProvider);

    return tasksAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      ),
      error: (error, _) => Center(
        child: Text(
          'Could not load tasks:\n$error',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      ),
      data: (tasks) {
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
            color: AppColors.background,
            child: Center(
              child: Text(
                'No tasks in this list',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: AppColors.textSecondary,
                    ),
              ),
            ),
          );
        }

        return ColoredBox(
          color: AppColors.background,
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
                    onToggleCompleted: (task, value) async {
                      final ok = await ref
                          .read(taskActionsProvider)
                          .setCompleted(task.id, value);
                      if (!context.mounted || ok) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Complete all prerequisite tasks first',
                          ),
                          duration: Duration(seconds: 2),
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
