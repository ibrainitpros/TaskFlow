import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/security/vault_crypto.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import 'vault_dek_provider.dart';
import 'vault_providers.dart';

/// Smart lists and overview nav ids — never vault-protect targets.
const vaultNonProjectNavIds = {
  'actual',
  'today',
  'upcoming',
  'anytime',
  'delegated',
  'completed',
};

/// Returns [selectedNavId] when it refers to a visible (non-hidden) project.
String? resolveActiveVisibleProjectId({
  required String selectedNavId,
  required List<Project> projects,
  required List<Tag> tags,
}) {
  if (vaultNonProjectNavIds.contains(selectedNavId)) return null;
  if (tags.any((tag) => tag.id == selectedNavId)) return null;
  final project = projects.where((p) => p.id == selectedNavId).firstOrNull;
  if (project == null || project.isHidden || project.isTemplate) return null;
  return selectedNavId;
}

final vaultVisibilityProvider = Provider<VaultVisibilityService>((ref) {
  return VaultVisibilityService(ref);
});

/// Projects visible in UI (hidden excluded unless vault revealed + decrypted).
final visibleProjectsProvider = FutureProvider<List<Project>>((ref) async {
  final projects = ref.watch(projectsProvider).value ?? const [];
  final revealed = ref.watch(vaultRevealedProvider);
  if (!revealed) {
    return projects.where((p) => !p.isHidden).toList();
  }
  final dek = ref.watch(vaultDekProvider);
  final crypto = ref.read(vaultCryptoProvider);
  return VaultVisibilityService.decryptProjects(projects, dek, crypto);
});

/// Tasks visible in UI (hidden excluded unless vault revealed + decrypted).
final visibleTasksProvider = FutureProvider<List<Task>>((ref) async {
  final tasks = ref.watch(tasksProvider).value ?? const [];
  final revealed = ref.watch(vaultRevealedProvider);
  if (!revealed) {
    return tasks.where((t) => !t.isHidden).toList();
  }
  final dek = ref.watch(vaultDekProvider);
  final crypto = ref.read(vaultCryptoProvider);
  return VaultVisibilityService.decryptTasks(tasks, dek, crypto);
});

class VaultVisibilityService {
  VaultVisibilityService(this._ref);

  final Ref _ref;

  VaultCrypto get _crypto => _ref.read(vaultCryptoProvider);

  Uint8List? get _dek => _ref.read(vaultDekProvider);

  static Future<List<Project>> decryptProjects(
    List<Project> projects,
    Uint8List? dek,
    VaultCrypto crypto,
  ) async {
    final results = <Project>[];
    for (final project in projects) {
      if (!project.isHidden) {
        results.add(project);
        continue;
      }
      if (dek == null || project.vaultCiphertext == null) {
        results.add(project.copyWith(name: vaultConcealedLabel));
        continue;
      }
      final payload =
          await crypto.decryptPayload(project.vaultCiphertext!, dek);
      results.add(
        project.copyWith(
          name: payload?['name'] as String? ?? vaultConcealedLabel,
        ),
      );
    }
    return results;
  }

  static Future<List<Task>> decryptTasks(
    List<Task> tasks,
    Uint8List? dek,
    VaultCrypto crypto,
  ) async {
    final results = <Task>[];
    for (final task in tasks) {
      if (!task.isHidden) {
        results.add(task);
        continue;
      }
      if (dek == null || task.vaultCiphertext == null) {
        results.add(
          task.copyWith(title: vaultConcealedLabel, clearNotes: true),
        );
        continue;
      }
      final payload = await crypto.decryptPayload(task.vaultCiphertext!, dek);
      if (payload == null) {
        results.add(
          task.copyWith(title: vaultConcealedLabel, clearNotes: true),
        );
        continue;
      }
      results.add(
        task.copyWith(
          title: payload['title'] as String? ?? vaultConcealedLabel,
          notes: payload['notes'] as String?,
          delegate: payload['delegate'] as String?,
          location: payload['location'] as String?,
        ),
      );
    }
    return results;
  }

  Future<void> protectProject(String projectId) async {
    final dek = _dek;
    if (dek == null) return;

    final projects = await _ref.read(projectRepositoryProvider).getAll();
    final project = projects.where((p) => p.id == projectId).firstOrNull;
    if (project == null || project.isHidden) return;

    final tasks = await _ref.read(taskRepositoryProvider).getAll();
    for (final task in tasks) {
      if (task.projectId == projectId && !task.isHidden) {
        await hideTask(task);
      }
    }
    await hideProject(project);
  }

  Future<void> hideProject(Project project) async {
    final dek = _dek;
    if (dek == null) return;

    final ciphertext = await _crypto.encryptPayload(
      projectVaultPayload(ProjectVaultFields(name: project.name)),
      dek,
    );
    final hidden = project.copyWith(
      isHidden: true,
      name: vaultConcealedLabel,
      vaultCiphertext: ciphertext,
    );
    await _ref.read(projectActionsProvider).saveProject(hidden);
  }

  Future<void> unhideProject(Project project) async {
    await unprotectProject(project.id);
  }

  /// Restores plaintext for a protected project and all of its tasks.
  Future<void> unprotectProject(String projectId) async {
    final dek = _dek;
    if (dek == null) return;

    final projects = await _ref.read(projectRepositoryProvider).getAll();
    final project = projects.where((p) => p.id == projectId).firstOrNull;
    if (project == null) return;

    if (project.isHidden && project.vaultCiphertext != null) {
      final payload =
          await _crypto.decryptPayload(project.vaultCiphertext!, dek);
      if (payload != null) {
        final restored = project.copyWith(
          isHidden: false,
          name: payload['name'] as String? ?? project.name,
          clearVaultCiphertext: true,
        );
        await _ref.read(projectActionsProvider).saveProject(restored);
      }
    }

    final tasks = await _ref.read(taskRepositoryProvider).getAll();
    for (final task in tasks) {
      if (task.projectId == projectId && task.isHidden) {
        await unhideTask(task);
      }
    }
  }

  Future<void> hideTask(Task task) async {
    final dek = _dek;
    if (dek == null) return;

    final ciphertext = await _crypto.encryptPayload(
      taskVaultPayload(
        TaskVaultFields(
          title: task.title,
          notes: task.notes,
          delegate: task.delegate,
          location: task.location,
        ),
      ),
      dek,
    );
    final hidden = task.copyWith(
      isHidden: true,
      title: vaultConcealedLabel,
      clearNotes: true,
      clearDelegate: true,
      clearLocation: true,
      vaultCiphertext: ciphertext,
      updatedAt: DateTime.now(),
    );
    await _ref.read(taskActionsProvider).saveTask(hidden);
  }

  Future<void> unhideTask(Task task) async {
    final dek = _dek;
    if (dek == null) return;

    if (task.vaultCiphertext == null) {
      if (!task.isHidden) return;
      final restored = task.copyWith(
        isHidden: false,
        clearVaultCiphertext: true,
        updatedAt: DateTime.now(),
      );
      await _ref.read(taskActionsProvider).saveTask(restored);
      return;
    }

    final payload = await _crypto.decryptPayload(task.vaultCiphertext!, dek);
    if (payload == null) return;

    final restored = task.copyWith(
      isHidden: false,
      title: payload['title'] as String? ?? task.title,
      notes: payload['notes'] as String?,
      delegate: payload['delegate'] as String?,
      location: payload['location'] as String?,
      clearVaultCiphertext: true,
      updatedAt: DateTime.now(),
    );
    await _ref.read(taskActionsProvider).saveTask(restored);
  }

  Future<void> migrateLegacyHidden() async {
    final dek = _dek;
    if (dek == null) return;

    final projects = await _ref.read(projectRepositoryProvider).getAll();
    for (final project in projects) {
      if (!project.isHidden || project.vaultCiphertext != null) continue;
      if (project.name == vaultConcealedLabel) continue;
      await hideProject(project);
    }

    final tasks = await _ref.read(taskRepositoryProvider).getAll();
    for (final task in tasks) {
      if (!task.isHidden || task.vaultCiphertext != null) continue;
      if (task.title == vaultConcealedLabel) continue;
      await hideTask(task);
    }
  }
}
