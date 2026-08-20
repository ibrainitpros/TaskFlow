import 'dependency_graph.dart';
import 'models/models.dart';

/// Flat project row for sidebar tree rendering.
class ProjectTreeEntry {
  const ProjectTreeEntry({
    required this.project,
    required this.depth,
  });

  final Project project;
  final int depth;
}

/// Cross-project gate rules for tasks linked to sub-projects.
abstract final class SubProjectGates {
  /// Sub-projects keyed by their gate task id.
  static Map<String, Project> subProjectByLinkedTaskId(
    Iterable<Project> projects,
  ) {
    final map = <String, Project>{};
    for (final project in projects) {
      final taskId = project.linkedTaskId;
      if (taskId != null && project.linkRole != null) {
        map[taskId] = project;
      }
    }
    return map;
  }

  /// Gate tasks that cannot be manually marked complete.
  static Set<String> gateTaskIds(Iterable<Project> projects) {
    return {
      for (final project in projects)
        if (project.linkedTaskId != null && project.linkRole != null)
          project.linkedTaskId!,
    };
  }

  /// Active = incomplete, not delegated, not dependency-blocked.
  static bool isGateTaskActive({
    required Task gateTask,
    required Set<String> dependencyBlocked,
  }) {
    if (gateTask.isCompleted || gateTask.isDelegated) return false;
    return !dependencyBlocked.contains(gateTask.id);
  }

  /// Entry tasks inside a project: incomplete with no incomplete in-project father.
  static Set<String> entryTaskIds({
    required Iterable<Task> projectTasks,
    required List<TaskDependency> dependencies,
  }) {
    final taskIds = {for (final t in projectTasks) t.id};
    final projectDeps = dependencies
        .where(
          (d) => taskIds.contains(d.fromTaskId) && taskIds.contains(d.toTaskId),
        )
        .toList();

    final incomplete = {
      for (final t in projectTasks)
        if (!t.isCompleted) t.id,
    };
    if (incomplete.isEmpty) return {};

    final fathers = <String, List<String>>{};
    for (final dep in projectDeps) {
      fathers.putIfAbsent(dep.toTaskId, () => []).add(dep.fromTaskId);
    }

    return {
      for (final taskId in incomplete)
        if (_hasNoIncompleteFather(taskId, fathers, incomplete)) taskId,
    };
  }

  static bool _hasNoIncompleteFather(
    String taskId,
    Map<String, List<String>> fathers,
    Set<String> incomplete,
  ) {
    for (final fatherId in fathers[taskId] ?? const <String>[]) {
      if (incomplete.contains(fatherId)) return false;
    }
    return true;
  }

  /// Parent-gate sub-project entry tasks blocked until gate task is active.
  static Set<String> subProjectGatedTaskIds({
    required Iterable<Project> projects,
    required Iterable<Task> tasks,
    required List<TaskDependency> dependencies,
    required Set<String> dependencyBlocked,
  }) {
    final tasksById = {for (final t in tasks) t.id: t};
    final tasksByProject = <String, List<Task>>{};
    for (final task in tasks) {
      tasksByProject.putIfAbsent(task.projectId, () => []).add(task);
    }

    final gated = <String>{};
    for (final project in projects) {
      if (project.linkRole != SubProjectLinkRole.parentGate) continue;
      final gateTaskId = project.linkedTaskId;
      if (gateTaskId == null) continue;

      final gateTask = tasksById[gateTaskId];
      if (gateTask == null) continue;

      if (isGateTaskActive(
        gateTask: gateTask,
        dependencyBlocked: dependencyBlocked,
      )) {
        continue;
      }

      final subTasks = tasksByProject[project.id] ?? const [];
      gated.addAll(
        entryTaskIds(
          projectTasks: subTasks,
          dependencies: dependencies,
        ),
      );
    }
    return gated;
  }

  /// All tasks in [subProjectId] are completed (empty sub-project counts as done).
  static bool isSubProjectComplete({
    required String subProjectId,
    required Iterable<Task> tasks,
  }) {
    final projectTasks =
        tasks.where((t) => t.projectId == subProjectId).toList();
    if (projectTasks.isEmpty) return true;
    return projectTasks.every((t) => t.isCompleted);
  }

  /// Sub-projects whose gate task should auto-complete.
  static List<Project> subProjectsReadyToCompleteGate({
    required Iterable<Project> projects,
    required Iterable<Task> tasks,
  }) {
    final tasksById = {for (final t in tasks) t.id: t};
    final ready = <Project>[];
    for (final project in projects) {
      final gateTaskId = project.linkedTaskId;
      if (gateTaskId == null || project.linkRole == null) continue;
      if (!isSubProjectComplete(subProjectId: project.id, tasks: tasks)) {
        continue;
      }
      final gateTask = tasksById[gateTaskId];
      if (gateTask != null && !gateTask.isCompleted) {
        ready.add(project);
      }
    }
    return ready;
  }

  /// True if assigning [childId]'s parent to [parentId] would create a cycle.
  static bool wouldCreateProjectCycle({
    required String parentId,
    required String childId,
    required List<Project> projects,
  }) {
    if (parentId == childId) return true;
    final parentById = {for (final p in projects) p.id: p.parentProjectId};
    var current = parentId;
    final seen = <String>{childId};
    while (true) {
      if (current == childId) return true;
      if (!seen.add(current)) return true;
      final next = parentById[current];
      if (next == null) return false;
      current = next;
    }
  }

  /// Depth-first tree of non-template projects ordered by [sortOrder] among siblings.
  static List<ProjectTreeEntry> projectTree(List<Project> projects) {
    final regular =
        projects.where((p) => !p.isTemplate).toList(growable: false);
    final byParent = <String?, List<Project>>{};
    for (final project in regular) {
      byParent.putIfAbsent(project.parentProjectId, () => []).add(project);
    }
    for (final children in byParent.values) {
      children.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    }

    final result = <ProjectTreeEntry>[];
    void walk(String? parentId, int depth) {
      final children = byParent[parentId] ?? const [];
      for (final project in children) {
        result.add(ProjectTreeEntry(project: project, depth: depth));
        walk(project.id, depth + 1);
      }
    }

    walk(null, 0);
    return result;
  }

  /// Combined dependency + sub-project gate blocking.
  static Set<String> combinedBlockedTaskIds({
    required Iterable<Task> tasks,
    required List<TaskDependency> dependencies,
    required Iterable<Project> projects,
  }) {
    final depBlocked = DependencyGraph.blockedTaskIds(
      tasks: tasks,
      dependencies: dependencies,
    );
    final gateBlocked = subProjectGatedTaskIds(
      projects: projects,
      tasks: tasks,
      dependencies: dependencies,
      dependencyBlocked: depBlocked,
    );
    return {...depBlocked, ...gateBlocked};
  }
}
