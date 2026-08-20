import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import '../repositories/project_repository.dart';
import '../repositories/team_repository.dart';
import 'supabase_mappers.dart';

class TeamCloudService {
  TeamCloudService({
    required this.projects,
    required this.team,
    SupabaseClient? client,
  }) : _client = client ?? Supabase.instance.client;

  final ProjectRepository projects;
  final TeamRepository team;
  final SupabaseClient _client;

  String? get _userId => _client.auth.currentUser?.id;

  Future<void> refreshProjectTeam(String projectId) async {
    final userId = _userId;
    if (userId == null) return;

    final project = await projects.getById(projectId);
    if (project == null) return;
    final ownerId = project.ownerUserId ?? userId;

    final memberRows = await _client
        .from('project_members')
        .select()
        .eq('owner_user_id', ownerId)
        .eq('project_id', projectId);

    final inviteRows = await _client
        .from('project_invites')
        .select()
        .eq('owner_user_id', ownerId)
        .eq('project_id', projectId)
        .eq('status', 'pending');

    final memberIds = <String>{userId, ownerId};
    for (final row in (memberRows as List)) {
      memberIds.add(
        Map<String, dynamic>.from(row as Map)['member_user_id'] as String,
      );
    }

    final profilesById = <String, Map<String, dynamic>>{};
    if (memberIds.isNotEmpty) {
      final profileRows = await _client
          .from('profiles')
          .select()
          .inFilter('user_id', memberIds.toList());
      for (final row in (profileRows as List)) {
        final map = Map<String, dynamic>.from(row as Map);
        profilesById[map['user_id'] as String] = map;
      }
    }

    final members = <ProjectMember>[];
    for (final row in (memberRows as List)) {
      final map = Map<String, dynamic>.from(row as Map);
      final mid = map['member_user_id'] as String;
      final profile = profilesById[mid];
      members.add(
        SupabaseMappers.memberFromRow(
          map,
          email: profile?['email'] as String?,
          displayName: profile?['display_name'] as String?,
        ),
      );
    }
    await team.replaceMembersForProject(projectId: projectId, members: members);

    final invites = <ProjectInvite>[];
    for (final row in (inviteRows as List)) {
      invites.add(
        SupabaseMappers.inviteFromRow(Map<String, dynamic>.from(row as Map)),
      );
    }
    await team.replaceInvitesForProject(projectId: projectId, invites: invites);
  }

  Future<UserProfile?> ownerProfile(Project project) async {
    final userId = _userId;
    if (userId == null) return null;
    final ownerId = project.ownerUserId ?? userId;
    final row = await _client
        .from('profiles')
        .select()
        .eq('user_id', ownerId)
        .maybeSingle();
    if (row == null) {
      final email = _client.auth.currentUser?.email;
      if (ownerId == userId && email != null) {
        return UserProfile(userId: ownerId, email: email);
      }
      return null;
    }
    return UserProfile(
      userId: row['user_id'] as String,
      email: row['email'] as String? ?? '',
      displayName: row['display_name'] as String?,
    );
  }

  Future<({ProjectInvite? invite, String message, bool emailSent})> invite({
    required String projectId,
    required String email,
    String? appUrl,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'invite-to-project',
        body: {
          'projectId': projectId,
          'email': email.trim().toLowerCase(),
          'appUrl': appUrl ?? 'https://tasksflow-web.web.app',
        },
      );

      final map = _asStringKeyedMap(response.data);
      if (response.status != 200) {
        await _persistInviteFromPayload(
          map,
          projectId: projectId,
        );
        throw StateError(
          _errorMessageFromPayload(map) ??
              'Invite email failed (${response.status})',
        );
      }

      if (map == null) {
        throw StateError('Invite failed: empty response');
      }

      final invite = await _persistInviteFromPayload(
        map,
        projectId: projectId,
      );

      final emailSent = map['emailSent'] == true;
      if (!emailSent) {
        throw StateError(
          _errorMessageFromPayload(map) ??
              'Invitation was created but the email was not sent',
        );
      }

      return (
        invite: invite,
        message: map['message']?.toString() ?? 'Invitation emailed',
        emailSent: true,
      );
    } on FunctionException catch (error) {
      final details = _asStringKeyedMap(error.details);
      await _persistInviteFromPayload(
        details,
        projectId: projectId,
      );
      throw StateError(
        _errorMessageFromPayload(details) ??
            error.reasonPhrase ??
            'Invite email failed (${error.status})',
      );
    }
  }

  Map<String, dynamic>? _asStringKeyedMap(Object? value) {
    if (value == null) return null;
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return <String, dynamic>{
        for (final entry in value.entries) entry.key.toString(): entry.value,
      };
    }
    return null;
  }

  String? _errorMessageFromPayload(Map<String, dynamic>? map) {
    final error = map?['error'];
    if (error == null) return null;
    return error.toString();
  }

  Future<ProjectInvite?> _persistInviteFromPayload(
    Map<String, dynamic>? map, {
    required String projectId,
  }) async {
    if (map == null) return null;
    final inviteRaw = map['invite'];
    if (inviteRaw is! Map) return null;
    final inviteMap = _asStringKeyedMap(inviteRaw);
    if (inviteMap == null) return null;

    final ownerId = _userId;
    final invite = SupabaseMappers.inviteFromRow(
      inviteMap,
      ownerUserId: ownerId,
      projectId: projectId,
    );
    await team.upsertInvite(invite);
    return invite;
  }

  Future<void> setCollaborationMode({
    required Project project,
    required CollaborationMode mode,
  }) async {
    final updated = project.copyWith(collaborationMode: mode);
    await projects.upsert(updated);
    final userId = project.ownerUserId ?? _userId!;
    await _client.from('projects').upsert(
          SupabaseMappers.projectToRow(updated, userId),
          onConflict: 'user_id,id',
        );
  }

  Future<void> removeMember({
    required Project project,
    required String memberUserId,
  }) async {
    final ownerId = project.ownerUserId ?? _userId!;
    await _client
        .from('project_members')
        .delete()
        .eq('owner_user_id', ownerId)
        .eq('project_id', project.id)
        .eq('member_user_id', memberUserId);
    await team.removeMember(projectId: project.id, memberUserId: memberUserId);
  }

  Future<void> revokeInvite({
    required Project project,
    required String inviteId,
  }) async {
    final ownerId = project.ownerUserId ?? _userId!;
    await _client
        .from('project_invites')
        .update({'status': 'revoked'})
        .eq('id', inviteId)
        .eq('owner_user_id', ownerId);
    await team.revokeInvite(inviteId);
  }

  Future<List<UserProfile>> teamProfilesForPicker(Project project) async {
    final userId = _userId;
    if (userId == null) return const [];

    final ownerId = project.ownerUserId ?? userId;
    final members = await team.getMembers(project.id);
    final ids = <String>{ownerId, ...members.map((m) => m.memberUserId)};

    final profiles = <UserProfile>[];
    try {
      final rows = await _client
          .from('profiles')
          .select()
          .inFilter('user_id', ids.toList());
      for (final row in (rows as List)) {
        final map = Map<String, dynamic>.from(row as Map);
        profiles.add(
          UserProfile(
            userId: map['user_id'] as String,
            email: map['email'] as String? ?? '',
            displayName: map['display_name'] as String?,
          ),
        );
      }
    } catch (e, st) {
      debugPrint('teamProfilesForPicker failed: $e\n$st');
    }

    // Ensure owner appears even if profile missing.
    if (!profiles.any((p) => p.userId == ownerId)) {
      final email = _client.auth.currentUser?.email ?? '';
      profiles.insert(
        0,
        UserProfile(
          userId: ownerId,
          email: ownerId == userId ? email : '',
          displayName: ownerId == userId ? 'You' : 'Owner',
        ),
      );
    }

    profiles.sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return profiles;
  }
}
