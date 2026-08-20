import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/models.dart';

class TeamRepository {
  TeamRepository(this._db);

  final AppDatabase _db;

  Stream<List<ProjectMember>> watchMembers(String projectId) {
    final query = _db.select(_db.projectMembers)
      ..where((t) => t.projectId.equals(projectId));
    return query.watch().map(
          (rows) => rows
              .map(
                (r) => ProjectMember(
                  ownerUserId: r.ownerUserId,
                  projectId: r.projectId,
                  memberUserId: r.memberUserId,
                  email: r.email,
                  displayName: r.displayName,
                  joinedAt: r.joinedAt,
                ),
              )
              .toList(),
        );
  }

  Future<List<ProjectMember>> getMembers(String projectId) async {
    final rows = await (_db.select(_db.projectMembers)
          ..where((t) => t.projectId.equals(projectId)))
        .get();
    return rows
        .map(
          (r) => ProjectMember(
            ownerUserId: r.ownerUserId,
            projectId: r.projectId,
            memberUserId: r.memberUserId,
            email: r.email,
            displayName: r.displayName,
            joinedAt: r.joinedAt,
          ),
        )
        .toList();
  }

  Future<List<ProjectInvite>> getInvites(String projectId) async {
    final rows = await (_db.select(_db.projectInvites)
          ..where(
            (t) =>
                t.projectId.equals(projectId) & t.status.equals('pending'),
          ))
        .get();
    return rows
        .map(
          (r) => ProjectInvite(
            id: r.id,
            ownerUserId: r.ownerUserId,
            projectId: r.projectId,
            email: r.email,
            status: r.status,
            createdAt: r.createdAt,
          ),
        )
        .toList();
  }

  Stream<List<ProjectInvite>> watchInvites(String projectId) {
    final query = _db.select(_db.projectInvites)
      ..where(
        (t) => t.projectId.equals(projectId) & t.status.equals('pending'),
      );
    return query.watch().map(
          (rows) => rows
              .map(
                (r) => ProjectInvite(
                  id: r.id,
                  ownerUserId: r.ownerUserId,
                  projectId: r.projectId,
                  email: r.email,
                  status: r.status,
                  createdAt: r.createdAt,
                ),
              )
              .toList(),
        );
  }

  Future<void> replaceMembersForProject({
    required String projectId,
    required List<ProjectMember> members,
  }) async {
    await _db.transaction(() async {
      await (_db.delete(_db.projectMembers)
            ..where((t) => t.projectId.equals(projectId)))
          .go();
      for (final m in members) {
        await _db.into(_db.projectMembers).insertOnConflictUpdate(
              ProjectMembersCompanion.insert(
                ownerUserId: m.ownerUserId,
                projectId: m.projectId,
                memberUserId: m.memberUserId,
                email: Value(m.email),
                displayName: Value(m.displayName),
                joinedAt: Value(m.joinedAt),
              ),
            );
      }
    });
  }

  Future<void> replaceInvitesForProject({
    required String projectId,
    required List<ProjectInvite> invites,
  }) async {
    await _db.transaction(() async {
      await (_db.delete(_db.projectInvites)
            ..where((t) => t.projectId.equals(projectId)))
          .go();
      for (final inv in invites) {
        await _db.into(_db.projectInvites).insertOnConflictUpdate(
              ProjectInvitesCompanion.insert(
                id: inv.id,
                ownerUserId: inv.ownerUserId,
                projectId: inv.projectId,
                email: inv.email,
                status: Value(inv.status),
                createdAt: Value(inv.createdAt),
              ),
            );
      }
    });
  }

  Future<void> clearAll() async {
    await _db.transaction(() async {
      await _db.delete(_db.projectInvites).go();
      await _db.delete(_db.projectMembers).go();
    });
  }

  Future<void> upsertMember(ProjectMember member) async {
    await _db.into(_db.projectMembers).insertOnConflictUpdate(
          ProjectMembersCompanion.insert(
            ownerUserId: member.ownerUserId,
            projectId: member.projectId,
            memberUserId: member.memberUserId,
            email: Value(member.email),
            displayName: Value(member.displayName),
            joinedAt: Value(member.joinedAt),
          ),
        );
  }

  Future<void> upsertInvite(ProjectInvite invite) async {
    await _db.into(_db.projectInvites).insertOnConflictUpdate(
          ProjectInvitesCompanion.insert(
            id: invite.id,
            ownerUserId: invite.ownerUserId,
            projectId: invite.projectId,
            email: invite.email,
            status: Value(invite.status),
            createdAt: Value(invite.createdAt),
          ),
        );
  }

  Future<void> removeMember({
    required String projectId,
    required String memberUserId,
  }) async {
    await (_db.delete(_db.projectMembers)
          ..where(
            (t) =>
                t.projectId.equals(projectId) &
                t.memberUserId.equals(memberUserId),
          ))
        .go();
  }

  Future<void> revokeInvite(String inviteId) async {
    await (_db.delete(_db.projectInvites)..where((t) => t.id.equals(inviteId)))
        .go();
  }
}
