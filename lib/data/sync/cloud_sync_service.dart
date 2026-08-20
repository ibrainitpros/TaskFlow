import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/app_database.dart';
import '../models/models.dart';
import '../repositories/project_repository.dart';
import '../repositories/tag_repository.dart';
import '../repositories/task_repository.dart';
import '../repositories/team_repository.dart';
import 'supabase_mappers.dart';

/// Cloud push/pull contract used by UI actions (tests can use [NoopCloudSync]).
abstract class CloudSync {
  Future<void> upsertProject(Project project);
  Future<void> deleteProject(String projectId);
  Future<void> upsertTag(Tag tag);
  Future<void> deleteTag(String tagId);
  Future<void> upsertTask(Task task);
  Future<void> deleteTask(String taskId);
  Future<void> upsertDependency(TaskDependency dependency);
  Future<void> deleteDependency({
    required String fromTaskId,
    required String toTaskId,
  });

  /// Upload owned local rows to cloud (used before pull / sign-out).
  Future<void> pushAllLocal();
}

class NoopCloudSync implements CloudSync {
  @override
  Future<void> upsertProject(Project project) async {}

  @override
  Future<void> deleteProject(String projectId) async {}

  @override
  Future<void> upsertTag(Tag tag) async {}

  @override
  Future<void> deleteTag(String tagId) async {}

  @override
  Future<void> upsertTask(Task task) async {}

  @override
  Future<void> deleteTask(String taskId) async {}

  @override
  Future<void> upsertDependency(TaskDependency dependency) async {}

  @override
  Future<void> deleteDependency({
    required String fromTaskId,
    required String toTaskId,
  }) async {}

  @override
  Future<void> pushAllLocal() async {}
}

/// Syncs Drift local cache with per-user Supabase tables (incl. shared projects).
class CloudSyncService implements CloudSync {
  CloudSyncService({
    required AppDatabase db,
    required ProjectRepository projects,
    required TagRepository tags,
    required TaskRepository tasks,
    required TeamRepository team,
    SupabaseClient? client,
  })  : _db = db,
        _projects = projects,
        _tags = tags,
        _tasks = tasks,
        _team = team,
        _client = client ?? Supabase.instance.client;

  final AppDatabase _db;
  final ProjectRepository _projects;
  final TagRepository _tags;
  final TaskRepository _tasks;
  final TeamRepository _team;
  final SupabaseClient _client;

  String? _lastInitialSyncUserId;

  String? get _userId => _client.auth.currentUser?.id;

  bool get isSignedIn => _userId != null;

  bool get hasCompletedInitialSync =>
      _userId != null && _lastInitialSyncUserId == _userId;

  /// Whether this signed-in user has any remote projects (owned or shared).
  Future<bool> isRemoteEmpty() async {
    if (!isSignedIn) return true;
    return (await _countRemoteProjects()) == 0;
  }

  /// Claim pending invites then sync.
  Future<void> syncOnSignIn() async {
    final userId = _userId;
    if (userId == null) return;
    if (_lastInitialSyncUserId == userId) return;

    await claimProjectInvites();

    final remoteCount = await _countRemoteProjects();
    if (remoteCount == 0) {
      await pushAllLocal();
    } else {
      // pushAllLocal runs inside pull so local-only rows (templates, etc.)
      // are uploaded before the local cache is replaced.
      await pullAllRemote();
    }
    _lastInitialSyncUserId = userId;
  }

  void clearInitialSyncMarker() {
    _lastInitialSyncUserId = null;
  }

  Future<int> claimProjectInvites() async {
    if (!isSignedIn) return 0;
    try {
      final result = await _client.rpc('claim_project_invites');
      if (result is int) return result;
      if (result is num) return result.toInt();
      return 0;
    } catch (e, st) {
      debugPrint('claim_project_invites failed: $e\n$st');
      return 0;
    }
  }

  String _cloudUserIdForProject(Project project) {
    final current = _userId!;
    if (project.ownerUserId != null &&
        project.ownerUserId!.isNotEmpty &&
        project.ownerUserId != current) {
      return project.ownerUserId!;
    }
    return current;
  }

  Future<String?> _cloudUserIdForProjectId(String projectId) async {
    final project = await _projects.getById(projectId);
    if (project == null) return _userId;
    return _cloudUserIdForProject(project);
  }

  /// Refresh local cache from cloud (owned + shared).
  ///
  /// Always uploads owned local rows first. Otherwise a full replace would
  /// drop anything that only exists in Drift (common for templates when a
  /// prior upsert was skipped or raced with an in-flight pull).
  Future<void> pullAllRemote() async {
    final userId = _userId;
    if (userId == null) return;

    await claimProjectInvites();
    try {
      await pushAllLocal();
    } catch (e, st) {
      debugPrint('pushAllLocal before pull failed: $e\n$st');
    }

    final projectRows = await _client.from('projects').select();
    final tagRows = await _client.from('tags').select();
    final taskRows = await _client.from('tasks').select();
    final taskTagRows = await _client.from('task_tags').select();
    final depRows = await _client.from('task_dependencies').select();
    final memberRows = await _client.from('project_members').select();
    final inviteRows = await _client
        .from('project_invites')
        .select()
        .eq('status', 'pending');

    final profileIds = <String>{};
    for (final row in (memberRows as List)) {
      final map = Map<String, dynamic>.from(row as Map);
      profileIds.add(map['member_user_id'] as String);
      profileIds.add(map['owner_user_id'] as String);
    }
    final profilesById = <String, Map<String, dynamic>>{};
    if (profileIds.isNotEmpty) {
      final profileRows = await _client
          .from('profiles')
          .select()
          .inFilter('user_id', profileIds.toList());
      for (final row in (profileRows as List)) {
        final map = Map<String, dynamic>.from(row as Map);
        profilesById[map['user_id'] as String] = map;
      }
    }

    final tagIdsByTask = <String, List<String>>{};
    for (final row in (taskTagRows as List)) {
      final map = Map<String, dynamic>.from(row as Map);
      final taskId = map['task_id'] as String;
      tagIdsByTask.putIfAbsent(taskId, () => []).add(map['tag_id'] as String);
    }

    await _db.clearAllData();

    for (final row in (projectRows as List)) {
      await _projects.upsert(
        SupabaseMappers.projectFromRow(
          Map<String, dynamic>.from(row as Map),
          currentUserId: userId,
        ),
      );
    }
    for (final row in (tagRows as List)) {
      await _tags.upsert(
        SupabaseMappers.tagFromRow(Map<String, dynamic>.from(row as Map)),
      );
    }
    for (final row in (taskRows as List)) {
      final map = Map<String, dynamic>.from(row as Map);
      final task = SupabaseMappers.taskFromRow(
        map,
        tagIds: tagIdsByTask[map['id'] as String] ?? const [],
      );
      await _tasks.upsert(task);
    }
    for (final row in (depRows as List)) {
      await _tasks.upsertDependency(
        SupabaseMappers.dependencyFromRow(
          Map<String, dynamic>.from(row as Map),
        ),
      );
    }

    final membersByProject = <String, List<ProjectMember>>{};
    for (final row in (memberRows as List)) {
      final map = Map<String, dynamic>.from(row as Map);
      final memberId = map['member_user_id'] as String;
      final profile = profilesById[memberId];
      final member = SupabaseMappers.memberFromRow(
        map,
        email: profile?['email'] as String?,
        displayName: profile?['display_name'] as String?,
      );
      membersByProject
          .putIfAbsent(member.projectId, () => [])
          .add(member);
    }
    for (final entry in membersByProject.entries) {
      await _team.replaceMembersForProject(
        projectId: entry.key,
        members: entry.value,
      );
    }

    final invitesByProject = <String, List<ProjectInvite>>{};
    for (final row in (inviteRows as List)) {
      final invite = SupabaseMappers.inviteFromRow(
        Map<String, dynamic>.from(row as Map),
      );
      invitesByProject.putIfAbsent(invite.projectId, () => []).add(invite);
    }
    for (final entry in invitesByProject.entries) {
      await _team.replaceInvitesForProject(
        projectId: entry.key,
        invites: entry.value,
      );
    }
  }

  /// Upload entire local Drift snapshot for projects owned by this user.
  @override
  Future<void> pushAllLocal() async {
    final userId = _userId;
    if (userId == null) return;

    final projects = await _projects.getAll();
    // Only push projects we own (shared projects already live under the owner).
    final owned = projects.where((p) => p.isOwnedBy(userId)).toList();
    final ownedIds = {for (final p in owned) p.id};

    final tags = await _tags.getAll();
    final tasks = await _tasks.getAll();
    final ownedTasks = tasks.where((t) => ownedIds.contains(t.projectId)).toList();
    final deps = await _tasks.getDependencies();
    final ownedTaskIds = {for (final t in ownedTasks) t.id};
    final ownedDeps = deps
        .where(
          (d) =>
              ownedTaskIds.contains(d.fromTaskId) &&
              ownedTaskIds.contains(d.toTaskId),
        )
        .toList();

    // Upsert projects one-by-one so a single bad row cannot block templates.
    for (final project in owned) {
      await _upsertProjectRow(project, userId);
    }
    if (tags.isNotEmpty) {
      await _client.from('tags').upsert(
            tags.map((t) => SupabaseMappers.tagToRow(t, userId)).toList(),
            onConflict: 'user_id,id',
          );
    }
    if (ownedTasks.isNotEmpty) {
      await _client.from('tasks').upsert(
            ownedTasks
                .map((t) => SupabaseMappers.taskToRow(t, userId))
                .toList(),
            onConflict: 'user_id,id',
          );
      final links = <Map<String, dynamic>>[];
      for (final task in ownedTasks) {
        for (final tagId in task.tagIds) {
          links.add(
            SupabaseMappers.taskTagToRow(
              taskId: task.id,
              tagId: tagId,
              userId: userId,
            ),
          );
        }
      }
      if (links.isNotEmpty) {
        await _client.from('task_tags').upsert(
              links,
              onConflict: 'user_id,task_id,tag_id',
            );
      }
    }
    if (ownedDeps.isNotEmpty) {
      await _client.from('task_dependencies').upsert(
            ownedDeps
                .map((d) => SupabaseMappers.dependencyToRow(d, userId))
                .toList(),
            onConflict: 'user_id,id',
          );
    }
  }

  Future<int> _countRemoteProjects() async {
    final rows = await _client.from('projects').select('id');
    return (rows as List).length;
  }

  Future<void> _safe(Future<void> Function() action) async {
    if (!isSignedIn) return;
    try {
      await action();
    } catch (e, st) {
      debugPrint('Cloud sync failed: $e\n$st');
    }
  }

  @override
  Future<void> upsertProject(Project project) async {
    if (!isSignedIn) return;
    final userId = _cloudUserIdForProject(project);
    await _upsertProjectRow(project, userId);
  }

  /// Writes [project] and confirms the row is visible under RLS.
  /// Templates additionally force `is_template=true` when a stale upsert would
  /// leave the cloud flag false.
  Future<void> _upsertProjectRow(Project project, String userId) async {
    final rows = await _client
        .from('projects')
        .upsert(
          SupabaseMappers.projectToRow(project, userId),
          onConflict: 'user_id,id',
        )
        .select('id, is_template');
    if ((rows as List).isEmpty) {
      throw StateError(
        'Project upsert blocked by RLS or failed: ${project.id}',
      );
    }
    final saved = Map<String, dynamic>.from(rows.first as Map);
    final remoteIsTemplate = SupabaseMappers.asBool(saved['is_template']);
    if (project.isTemplate && !remoteIsTemplate) {
      final patched = await _client
          .from('projects')
          .update({'is_template': true})
          .eq('user_id', userId)
          .eq('id', project.id)
          .select('id, is_template');
      if ((patched as List).isEmpty ||
          !SupabaseMappers.asBool(
            Map<String, dynamic>.from(patched.first as Map)['is_template'],
          )) {
        throw StateError(
          'Failed to set is_template=true for project ${project.id}',
        );
      }
    }
  }

  @override
  Future<void> deleteProject(String projectId) => _safe(() async {
        final cloudUserId = await _cloudUserIdForProjectId(projectId);
        var q = _client.from('projects').delete().eq('id', projectId);
        if (cloudUserId != null) {
          q = q.eq('user_id', cloudUserId);
        }
        await q;
      });

  @override
  Future<void> upsertTag(Tag tag) => _safe(() async {
        final userId = _userId!;
        await _client.from('tags').upsert(
              SupabaseMappers.tagToRow(tag, userId),
              onConflict: 'user_id,id',
            );
      });

  @override
  Future<void> deleteTag(String tagId) => _safe(() async {
        await _client.from('tags').delete().eq('id', tagId);
      });

  @override
  Future<void> upsertTask(Task task) => _safe(() async {
        final userId = await _cloudUserIdForProjectId(task.projectId) ?? _userId!;
        await _client.from('tasks').upsert(
              SupabaseMappers.taskToRow(task, userId),
              onConflict: 'user_id,id',
            );
        await _client
            .from('task_tags')
            .delete()
            .eq('task_id', task.id)
            .eq('user_id', userId);
        if (task.tagIds.isNotEmpty) {
          await _client.from('task_tags').upsert(
                [
                  for (final tagId in task.tagIds)
                    SupabaseMappers.taskTagToRow(
                      taskId: task.id,
                      tagId: tagId,
                      userId: userId,
                    ),
                ],
                onConflict: 'user_id,task_id,tag_id',
              );
        }
      });

  @override
  Future<void> deleteTask(String taskId) => _safe(() async {
        final task = await _tasks.getById(taskId);
        final cloudUserId = task == null
            ? _userId
            : await _cloudUserIdForProjectId(task.projectId);
        var q = _client.from('tasks').delete().eq('id', taskId);
        if (cloudUserId != null) {
          q = q.eq('user_id', cloudUserId);
        }
        await q;
      });

  @override
  Future<void> upsertDependency(TaskDependency dependency) => _safe(() async {
        final from = await _tasks.getById(dependency.fromTaskId);
        final userId = from == null
            ? _userId!
            : (await _cloudUserIdForProjectId(from.projectId) ?? _userId!);
        await _client.from('task_dependencies').upsert(
              SupabaseMappers.dependencyToRow(dependency, userId),
              onConflict: 'user_id,id',
            );
      });

  @override
  Future<void> deleteDependency({
    required String fromTaskId,
    required String toTaskId,
  }) =>
      _safe(() async {
        final from = await _tasks.getById(fromTaskId);
        final cloudUserId = from == null
            ? _userId
            : await _cloudUserIdForProjectId(from.projectId);
        var q = _client
            .from('task_dependencies')
            .delete()
            .eq('from_task_id', fromTaskId)
            .eq('to_task_id', toTaskId);
        if (cloudUserId != null) {
          q = q.eq('user_id', cloudUserId);
        }
        await q;
      });
}
