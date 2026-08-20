import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/core/security/vault_crypto.dart';
import 'package:taskflow/data/models/models.dart';
import 'package:taskflow/features/vault/vault_visibility.dart';

void main() {
  group('resolveActiveVisibleProjectId', () {
    final createdAt = DateTime(2026);
    final project = Project(
      id: 'p1',
      name: 'Work',
      sortOrder: 0,
      createdAt: createdAt,
    );
    final hiddenProject = Project(
      id: 'p2',
      name: 'Hidden',
      sortOrder: 1,
      createdAt: createdAt,
      isHidden: true,
    );
    const tag = Tag(
      id: 'tag1',
      name: 'Travel',
      colorValue: 0xFF0000,
      sortOrder: 0,
    );

    test('returns project id when a visible project is selected', () {
      expect(
        resolveActiveVisibleProjectId(
          selectedNavId: 'p1',
          projects: [project, hiddenProject],
          tags: const [tag],
        ),
        'p1',
      );
    });

    test('returns null for smart lists and overview nav ids', () {
      for (final id in vaultNonProjectNavIds) {
        expect(
          resolveActiveVisibleProjectId(
            selectedNavId: id,
            projects: [project],
            tags: const [tag],
          ),
          isNull,
        );
      }
    });

    test('returns null when a tag is selected', () {
      expect(
        resolveActiveVisibleProjectId(
          selectedNavId: 'tag1',
          projects: [project],
          tags: const [tag],
        ),
        isNull,
      );
    });

    test('returns null when the selected project is already hidden', () {
      expect(
        resolveActiveVisibleProjectId(
          selectedNavId: 'p2',
          projects: [project, hiddenProject],
          tags: const [],
        ),
        isNull,
      );
    });

    test('returns null when the selected project is a template', () {
      final template = Project(
        id: 'template-1',
        name: 'Template',
        sortOrder: 2,
        createdAt: createdAt,
        isTemplate: true,
      );
      expect(
        resolveActiveVisibleProjectId(
          selectedNavId: 'template-1',
          projects: [project, template],
          tags: const [],
        ),
        isNull,
      );
    });
  });

  test('hidden tasks excluded when vault not revealed', () async {
    final tasks = [
      Task(
        id: 't1',
        projectId: 'p1',
        title: 'Visible',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
      Task(
        id: 't2',
        projectId: 'p1',
        title: 'Hidden',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
        isHidden: true,
        vaultCiphertext: 'v1:abc',
      ),
    ];

    final visible = tasks.where((t) => !t.isHidden).toList();
    expect(visible, hasLength(1));
    expect(visible.first.id, 't1');
  });

  test('decryptTasks restores sensitive fields when DEK available', () async {
    final crypto = VaultCrypto();
    final dek = crypto.generateDek();
    final ciphertext = await crypto.encryptPayload(
      taskVaultPayload(
        const TaskVaultFields(
          title: 'Secret',
          notes: 'Notes',
        ),
      ),
      dek,
    );

    final tasks = [
      Task(
        id: 't1',
        projectId: 'p1',
        title: vaultConcealedLabel,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
        isHidden: true,
        vaultCiphertext: ciphertext,
      ),
    ];

    final decrypted = await VaultVisibilityService.decryptTasks(
      tasks,
      dek,
      crypto,
    );

    expect(decrypted.first.title, 'Secret');
    expect(decrypted.first.notes, 'Notes');
  });

  test('decryptTasks masks content when DEK missing', () async {
    final tasks = [
      Task(
        id: 't1',
        projectId: 'p1',
        title: vaultConcealedLabel,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
        isHidden: true,
        vaultCiphertext: 'v1:invalid',
      ),
    ];

    final decrypted = await VaultVisibilityService.decryptTasks(
      tasks,
      null,
      VaultCrypto(),
    );

    expect(decrypted.first.title, vaultConcealedLabel);
    expect(decrypted.first.notes, isNull);
  });
}
